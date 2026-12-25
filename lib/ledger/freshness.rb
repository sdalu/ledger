# frozen_string_literal: true

require "date"
require "time"

require "ledger/delegates"
require "ledger/outcomes"
require "ledger/threads_events"

module Ledger
    # How lately a ledger was written, against how lately its session
    # worked (docs/journal.md, section 3): the ledger's last write is its
    # newest event; the session's activity is the newest of its edit
    # record's last change (`edits/SESSION`, touched by every edit) and
    # of the delegate calls seen for it (`delegates/SESSION`), both beside
    # the journal. A ledger is stale when the activity is newer than the
    # last write by more than STALE_AFTER; the status line and the
    # viewer's header then say `stale since HH:MM`, HH:MM being the last
    # write. Two outcome rows of the threads mechanism `freshness` count
    # it: `stale-shown` when a status line first shows a ledger stale,
    # `write-after-stale` when a write lands on a ledger last shown stale.
    module Freshness
        # How far (ms) the session's activity may run ahead of the
        # ledger's last write before the ledger is stale; the design's 20
        # minutes.
        STALE_AFTER = 20 * 60_000
        # The outcome rule of a stale ledger shown.
        SHOWN = "freshness.stale-shown"

        # WRITTEN: the ledger's last event, epoch ms; STALE_SINCE: that
        # same time when the ledger is stale, else nil.
        Mark = Data.define(:written, :stale_since)

        module_function

        # The Mark of ledger LEDGER_ID, its session's activity read
        # beside JOURNAL (the journal's path); nil when the ledger has no
        # event. SESSION nil is no activity, so never stale.
        def read(db, ledger_id, journal:, session: nil)
            written = db[:events].where(ledger_id:).max(:at) or return
            mark(written, activity(session, journal))
        end

        # The Mark of ledger LEDGER_ID as a viewer sees it, with no
        # session of its own: stale when any session linked to the ledger
        # shows the activity.
        def linked(db, ledger_id, journal:)
            written = db[:events].where(ledger_id:).max(:at) or return
            mark(written, linked_activity(db, ledger_id, journal))
        end

        def linked_activity(db, ledger_id, journal)
            return unless db.table_exists?(:session_ledgers)

            db[:session_ledgers].where(ledger_id:).select_map(:session_id)
                                .filter_map { activity(it, journal) }.max
        end

        def mark(written, active)
            stale = active && active - written > STALE_AFTER
            Mark.new(written:, stale_since: (written if stale))
        end

        # The newest activity (epoch ms) of SESSION, nil when none is kept.
        def activity(session, journal)
            return unless Delegates::BARE.match?(session.to_s)

            seen = Delegates.lines(session, journal:).filter_map do |line|
                Integer(line[1], exception: false) if line[0] == "C"
            end
            [*seen, edited(session, journal)].compact.max
        end

        # When SESSION last edited (epoch ms): its edit record's time.
        def edited(session, journal)
            record = File.join(File.dirname(journal), "edits", session)
            (File.mtime(record).to_f * 1000).to_i if File.file?(record)
        end

        # The time ledger LEDGER_ID has stood stale since as ISO 8601, for
        # a viewer; nil when it is not stale.
        def stale_since(db, ledger_id, journal:)
            since = linked(db, ledger_id, journal:)&.stale_since
            Time.at(since / 1000).iso8601 if since
        end

        # `10:05`, or `2026-12-23 10:05` when MS is not NOW's day.
        def clock(ms, now: Time.now)
            time = Time.at(ms / 1000).localtime
            time.strftime(time.to_date == now.to_date ? "%H:%M" : "%F %H:%M")
        end

        # The clauses a status line appends: `written HH:MM`, then
        # `stale since HH:MM` when the ledger is stale.
        def clauses(mark, now: Time.now)
            return [] unless mark

            ["written #{clock(mark.written, now:)}",
             ("stale since #{clock(mark.stale_since, now:)}" if
                 mark.stale_since)].compact
        end

        # Records `freshness.stale-shown` when MARK is stale, once per
        # stale-since time for the session and ledger; -> whether it
        # wrote. PATH is the journal of the command or hook that shows
        # the line; DB the connection the caller holds on it, nil for a
        # hook, which has none open.
        def shown(ledger_id, mark, path:, session: Outcomes.session, db: nil)
            return false unless mark&.stale_since

            detail = "since #{Time.at(mark.stale_since / 1000).iso8601}"
            return false if last_shown(db, path, ledger_id, session) == detail

            ThreadsEvents.record(mechanism: "freshness", event: "stale-shown",
                                 ledger_id:, session:, detail:, path:,
                                 err: nil)
        end

        def last_shown(db, path, ledger_id, session)
            own = (Sequel.sqlite(path, readonly: true) unless db)
            rows = (db || own)[:outcomes]
            rows.where(kind: "threads", rule: SHOWN, ledger_id:, session:)
                .order(Sequel.desc(:id)).get(:detail)
        ensure
            own&.disconnect
        end

        # After the write RESULT (a Write::Result, committed, not a dry
        # run) on the journal JOURNAL holds: records
        # `freshness.write-after-stale` when the ledger was last shown
        # stale, that is when a stale-shown row is newer than the event
        # before this one. The outcome failing costs nothing of the write.
        def after_write(journal, result)
            db = journal.db
            return if result.dry || !db.table_exists?(:outcomes)

            ledger_id = result.event[:ledger_id]
            return unless shown_since?(db, ledger_id, result.event[:id])

            ThreadsEvents.record(mechanism: "freshness",
                                 event: "write-after-stale", ledger_id:,
                                 path: journal.path, err: nil)
        end

        # Whether a stale-shown row of the ledger is newer than its event
        # before EVENT_ID.
        def shown_since?(db, ledger_id, event_id)
            shown = db[:outcomes].where(kind: "threads", rule: SHOWN,
                                        ledger_id:).max(:at) or return false
            earlier = db[:events].where(ledger_id:).where { id < event_id }
            shown >= earlier.max(:at).to_i
        end
    end
end
