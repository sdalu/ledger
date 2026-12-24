# frozen_string_literal: true

require "test_helper"
require_relative "support/edit_record_file"
require_relative "support/ledger_fixture"

# The ledger's last write in the head of its page: `Last written HH:MM`
# (the ISO date before the time when it is not today), and `stale since`
# when a session linked to the ledger worked on past it.
class WrittenHeaderTest < ViewerTest
    include LedgerFixture

    MIN = 60_000
    SESSION = "s-viewer"

    def head = page[%r{<p class="receipt">.*?</p>}m]

    def test_the_head_says_when_the_ledger_was_last_written
        clock = Time.at(@journal.db[:events].max(:at) / 1000).strftime("%H:%M")

        assert_equal "<p class=\"receipt\">Last written <span data-age>" \
                     "#{clock}</span></p>", head
    end

    def test_a_write_of_another_day_carries_its_date
        at = Time.new(2026, 12, 20, 9, 5).to_i * 1000
        @journal.db[:events].update(at:)

        assert_includes head, "Last written <span data-age>2026-12-20 09:05</"
    end

    def test_a_session_working_on_past_the_write_makes_the_head_stale
        written = Ledger::Write.now - 3_600_000
        @journal.db[:events].update(at: written)
        link_session(written + (25 * MIN))
        clock = Time.at(written / 1000).strftime("%H:%M")

        assert_includes head, "<span class=\"stale\"> · stale since " \
                              "<span data-age>#{clock}</span></span>"
    end

    def test_a_session_ten_minutes_past_the_write_leaves_the_head_alone
        written = Ledger::Write.now - 3_600_000
        @journal.db[:events].update(at: written)
        link_session(written + (10 * MIN))

        refute_includes head, "stale"
    end

    def test_a_session_linked_to_another_ledger_makes_nothing_stale
        written = Ledger::Write.now - 3_600_000
        @journal.db[:events].update(at: written)
        link_session(written + (25 * MIN), ledger: Fixture.alpha(@dir))

        refute_includes head, "stale"
    end

    private

    # SESSION linked to a ledger (gamma by default), its edit record last
    # changed at MS.
    def link_session(ms, ledger: @ledger)
        db = @journal.db
        id = db[:ledgers].where(place: File.dirname(ledger)).get(:id)
        db[:sessions].insert(session_id: SESSION, cwd: "/work", at: ms)
        db[:session_ledgers].insert(session_id: SESSION, ledger_id: id)
        EditRecordFile.touch(@journal.path, SESSION, ms)
    end
end
