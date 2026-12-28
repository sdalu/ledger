# frozen_string_literal: true

require "digest"

require "ledger"
require "ledger/abandon"
require "ledger/gate_stamp"
require "ledger/read"
require "ledger/waker"

require_relative "derived"
require_relative "memo"
require_relative "observed"
require_relative "render/age"
require_relative "stale_mark"

module LedgerViewer
    # The live ledgers of the journal, listed afresh each time, and what a
    # page reads of one: its JSON v1 document (Ledger::Read), its facts
    # (ThreadsFacts) and what moved in it (MovedLately), each derived once
    # per version of the ledger and the minute (Memo). A closed
    # ledger keeps its live one's address, so its URL id would name the
    # live one: it is told by its row id, L<n> (`closed`, `find_closed`),
    # never among `all`.
    class Ledgers
        # id: what names a ledger in a URL, the first ten hex digits of
        # sha1(address); path: its address; ledger_id: its row; version:
        # its last event, which moves whenever the ledger does.
        Entry = Data.define(:id, :path, :project, :ledger_id, :version)

        # A closed ledger: its entry (id "L<n>"), when it closed (a Time)
        # and whether it was abandoned rather than finished.
        Closed = Data.define(:entry, :closed_at, :abandoned)

        # What names a closed ledger in a URL.
        CLOSED_ID = /\AL[1-9]\d*\z/

        # derived: what is derived from each ledger's rows (Derived), where
        # the pages keep what they derive too.
        attr_reader :journal, :derived

        def initialize(journal, memo: Memo.new)
            @journal = journal
            @derived = Derived.new(journal, memo)
        end

        # Every live ledger, in the journal's order: one read of the
        # journal, which a request makes once and hands down.
        def all
            seen = Observed.read(@journal.path)
            @derived.known(:live, live_rows.map { entry(it, seen) })
        end

        def find(lid) = all.find { it.id == lid }

        # Every closed ledger, the last closed first.
        def closed
            rows = closed_rows.order(Sequel.desc(:closed_at),
                                     Sequel.desc(:id)).all
            gone = Ledger::Abandon.ids(@journal.db, rows.map { it[:id] })
            list = rows.map { closed_of(it, gone.include?(it[:id])) }
            @derived.known(:closed, list, &:entry)
        end

        # The closed ledger LID (L<n>) names, or nil: a live ledger, a row
        # the journal lacks and a name of another shape are not found.
        def find_closed(lid)
            return unless CLOSED_ID.match?(lid)

            row = closed_rows.where(id: lid[1..].to_i).first or return
            gone = Ledger::Abandon.abandoned?(@journal.db, row[:id])
            closed_of(row, gone)
        end

        # The entry a page or a picture names by LID: a live ledger's
        # URL id, or a closed one's L<n>; nil when none.
        def locate(lid)
            return find(lid) unless CLOSED_ID.match?(lid)

            find_closed(lid)&.entry
        end

        # The ledger's JSON v1 document, string keys, its own to write
        # into (the journal's part is kept as text, DocumentText).
        def read(entry)
            document = stamped(Ledger::Read.parse(@derived.text(entry)))
            Observed.document(StaleMark.mark(document, @journal, entry),
                              @journal.path, entry.path)
        end

        # What the threads page reads of the ledger beyond its document
        # (ThreadsFacts).
        def threads_facts(entry) = @derived.facts(entry)

        # The document with each piece's captured diff told the last tree
        # a gate passed for its project (`stamped`, nil when no verdict is
        # readable or the diff kept no checkout).
        def stamped(document)
            last = {}
            document["pieces"].each do |piece|
                diff = piece["diff"] or next
                place = diff["place"]
                last[place] = stamp_of(place) unless last.key?(place)
                diff["stamped"] = last[place]
            end
            document
        end

        # The last tree a gate passed in the repository of the checkout
        # PLACE, or nil: read once per checkout, not once per piece.
        def stamp_of(place) = (Ledger::GateStamp.last_green(place) if place)

        # The bytes and type of a picture's file, or nil: NAME is a
        # picture of the ledger, PATH its file under it ("" for one file).
        def picture(entry, name, path)
            @journal.db[:pictures].join(:picture_blobs, sha256: :sha256)
                    .where(ledger_id: entry.ledger_id, name:, path:)
                    .select(:type, :bytes).first
        end

        # The picture REST names, NAME or NAME/PATH, or nil: a name may
        # hold a slash, so the longest name leading REST is the one.
        def picture_at(entry, rest)
            name = picture_names(entry)
                   .select { rest == it || rest.start_with?("#{it}/") }
                   .max_by(&:length) or return
            picture(entry, name, rest[(name.length + 1)..].to_s)
        end

        # The names of a ledger's pictures.
        def picture_names(entry)
            @journal.db[:pictures].where(ledger_id: entry.ledger_id)
                    .distinct.select_map(:name)
        end

        # The waker of a ledger: whether it is on, and its wakes, newest
        # first.
        Waking = Data.define(:on, :wakes)

        def waker(entry)
            db = @journal.db
            on = db[:ledgers].where(id: entry.ledger_id).get(:waker)
            Waking.new(on:, wakes: Ledger::Waker.wakes(db, entry.ledger_id))
        end

        # The waker of a ledger switched ON (true) or off, in one event
        # of ACTOR.
        def switch_waker(entry, on, actor:)
            Ledger::Waker.switch(@journal, entry.path, on, actor:)
        end

        def self.url_id(address) = Digest::SHA1.hexdigest(address)[0, 10]

        private

        def live_rows
            db = @journal.db
            last = db[:events].where(ledger_id: Sequel[:ledgers][:id])
                              .select { max(:id) }
            db[:ledgers].where(closed_at: nil).order(:id)
                        .select_append(last.as(:version)).all
        end

        def closed_rows
            db = @journal.db
            last = db[:events].where(ledger_id: Sequel[:ledgers][:id])
                              .select { max(:id) }
            db[:ledgers].exclude(closed_at: nil)
                        .select_append(last.as(:version))
        end

        def closed_of(row, abandoned)
            entry = entry(row).with(id: "L#{row[:id]}")
            Closed.new(entry:, abandoned:,
                       closed_at: Time.at(row[:closed_at] / 1000.0))
        end

        # SEEN (Observed.read) moves the version of a ledger a delegate
        # was seen working.
        def entry(row, seen = {})
            address = Ledger::Address.of(row).to_s
            Entry.new(id: self.class.url_id(address), path: address,
                      project: row[:project], ledger_id: row[:id],
                      version: Observed.version(row[:version] || 0, address,
                                                seen))
        end
    end
end
