# frozen_string_literal: true

require_relative "helper"
require_relative "../support/edit_record_file"
require_relative "../support/noon_today"
require "ledger/derive"
require "ledger/freshness"

# A ledger's last write and the session's activity beside it: the
# clauses of the status line (today, another day), the stale mark (the
# activity more than 20 minutes past the last write), and the two
# outcome rows of the mechanism `freshness`.
class FreshnessTest < JournalTest
    include NoonToday

    Freshness = Ledger::Freshness
    SESSION = "s-fresh"
    MIN = 60_000

    def setup
        super
        @written = Ledger::Write.now - (2 * MIN)
        @journal.db[:events].update(at: @written)
        write("touch", [], at: @written) { nil }
    end

    # The edit record of SESSION, last changed MINUTES after the write.
    def edited_at(minutes, session: SESSION)
        EditRecordFile.touch(@journal.path, session,
                             @written + (minutes * MIN))
    end

    def linked
        Freshness.linked(db, @ledger[:id], journal: @journal.path)
    end

    def mark(session: SESSION)
        Freshness.read(db, @ledger[:id], journal: @journal.path, session:)
    end

    def status_line(mark)
        Ledger::Derive::StatusLine.new(derive, freshness: mark).to_s
    end

    def show
        Freshness.shown(@ledger[:id], mark, path: @journal.path,
                                            session: SESSION, db:)
    end

    def derive
        snapshot = Ledger::Snapshot.read(db, @ledger[:id])
        Ledger::Derive.read(db, snapshot)
    end

    def test_the_last_write_is_the_newest_event
        assert_equal @written, mark.written
    end

    def test_activity_25_minutes_after_the_write_is_stale
        edited_at(25)

        assert_equal @written, mark.stale_since
    end

    def test_activity_10_minutes_after_the_write_is_not_stale
        edited_at(10)

        assert_nil mark.stale_since
    end

    def test_a_delegate_call_is_activity_too
        Ledger::Delegates.append(SESSION, "C", @written + (30 * MIN), "a1",
                                 "pre", "Bash", "", journal: @journal.path)

        assert_equal @written, mark.stale_since
    end

    def test_another_sessions_activity_is_not_this_ones
        edited_at(25, session: "s-other")

        assert_nil mark.stale_since
        assert_nil mark(session: nil).stale_since
    end

    def test_a_viewer_with_no_session_reads_the_linked_ones
        edited_at(25)

        assert_nil linked.stale_since
        db[:sessions].insert(session_id: SESSION, cwd: "/work", at: @written)
        db[:session_ledgers].insert(session_id: SESSION,
                                    ledger_id: @ledger[:id])
        assert_equal @written, linked.stale_since
    end

    def test_the_status_line_says_when_the_ledger_was_written_today
        @journal.db[:events].update(at: noon_today)
        clock = Time.at(db[:events].max(:at) / 1000).strftime("%H:%M")

        assert_match(/ · written #{clock}\z/, status_line(mark))
    end

    def test_the_status_line_dates_a_write_of_another_day
        at = Time.new(2026, 12, 20, 9, 5).to_i * 1000
        @journal.db[:events].update(at:)

        assert_match(/ · written 2026-12-20 09:05\z/, status_line(mark))
    end

    def test_a_stale_line_says_since_when_before_the_close_proposal
        edited_at(25)
        line = status_line(mark)

        assert_match(/ · written \d\d:\d\d · stale since \d\d:\d\d\z/, line)
    end

    def test_a_line_with_no_mark_is_as_it_was
        refute_match(/written/, status_line(nil))
    end
end

# The two outcome rows of the mechanism `freshness`.
class FreshnessRowsTest < JournalTest
    Freshness = Ledger::Freshness
    SESSION = "s-fresh"
    MIN = 60_000

    def setup
        super
        @written = Ledger::Write.now - (2 * MIN)
        @journal.db[:events].update(at: @written)
        write("touch", [], at: @written) { nil }
    end

    # The edit record of SESSION, last changed MINUTES after the write.
    def edited_at(minutes, session: SESSION)
        EditRecordFile.touch(@journal.path, session,
                             @written + (minutes * MIN))
    end

    def linked
        Freshness.linked(db, @ledger[:id], journal: @journal.path)
    end

    def mark(session: SESSION)
        Freshness.read(db, @ledger[:id], journal: @journal.path, session:)
    end

    def status_line(mark)
        Ledger::Derive::StatusLine.new(derive, freshness: mark).to_s
    end

    def show
        Freshness.shown(@ledger[:id], mark, path: @journal.path,
                                            session: SESSION, db:)
    end

    def derive
        snapshot = Ledger::Snapshot.read(db, @ledger[:id])
        Ledger::Derive.read(db, snapshot)
    end

    def test_the_stale_line_is_recorded_once
        edited_at(25)
        2.times do
            show
        end
        rows = db[:outcomes].where(rule: "freshness.stale-shown")

        assert_equal [["threads", SESSION, @ledger[:id]]],
                     rows.select_map(%i[kind session ledger_id])
        assert_match(/\Asince \d{4}-\d\d-\d\dT/, rows.get(:detail))
    end

    def test_a_ledger_not_stale_records_nothing
        edited_at(10)
        show

        assert_equal 0, db[:outcomes].where(kind: "threads").count
    end

    def test_a_write_after_a_stale_line_is_recorded_in_the_writers_journal
        edited_at(25)
        show
        sleep 0.01
        write("touch", []) { nil }
        sleep 0.01
        write("touch", []) { nil }
        rows = db[:outcomes].where(rule: "freshness.write-after-stale")

        assert_equal [@ledger[:id]], rows.select_map(:ledger_id)
    end

    def test_a_write_on_a_ledger_never_shown_stale_records_nothing
        edited_at(25)
        write("touch", []) { nil }

        assert_equal 0, db[:outcomes].where(kind: "threads").count
    end
end
