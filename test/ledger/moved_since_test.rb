# frozen_string_literal: true

require_relative "render/helper"
require_relative "../support/moved_since_journal"

require "ledger/ledger_seen"
require "ledger/moved_since"
require "ledger/read"

# What moved since a time, read from the events: the items that ask
# something of the user apart from the rest, each once with its code,
# title and one phrase, and nothing from before the time.
class MovedSinceTest < RenderTest
    include MovedSinceJournal

    def setup
        super
        @zone = ENV.fetch("TZ", nil)
        ENV["TZ"] = "Etc/GMT-1"
        build
    end

    def teardown
        ENV["TZ"] = @zone
        super
    end

    def test_a_question_asked_and_still_open_is_for_you
        assert_includes for_you, ["O2", "Title 2", "asked"]
    end

    def test_a_piece_put_to_your_word_is_for_you_whatever_else_moved_in_it
        assert_equal([["P1", "Piece 1", "your word: commit"]],
                     for_you.select { |row| row[0] == "P1" })
        assert_empty(moved.select { |row| row[0] == "P1" })
    end

    def test_an_ask_answered_and_unread_is_for_you
        assert_includes for_you, ["U1", "the user's words", "answered"]
    end

    def test_a_trigger_fired_is_for_you
        assert_includes for_you, ["P3", "Piece 3", "trigger fired"]
    end

    def test_everything_else_is_moved_with_what_changed
        assert_equal([["P2", "Piece 2", "planned → out"],
                      ["O3", "Title 3", "asked, then closed"],
                      ["D1", "a check", "met"]],
                     moved.sort_by { |row| %w[P2 O3 D1].index(row[0]) })
    end

    def test_an_item_written_only_before_the_time_is_in_neither_list
        codes = (for_you + moved).map(&:first)

        refute_includes codes, "O1"
        refute_includes codes, "P4"
    end

    def test_each_item_comes_once_newest_first
        found = read
        codes = (found[:for_you] + found[:moved]).map { |item| item[:code] }
        times = found[:for_you].map { |item| item[:at] }

        assert_equal codes.uniq, codes
        assert_equal times.sort.reverse, times
    end

    def test_a_later_time_leaves_less
        found = Ledger::MovedSince.read(db, snapshot_now, T0 + (5 * MINUTE))

        assert_equal(%w[P3], found[:for_you].map { |item| item[:code] })
        assert_equal(%w[D1], found[:moved].map { |item| item[:code] })
    end

    def test_a_time_after_everything_leaves_nothing
        found = Ledger::MovedSince.read(db, snapshot_now, T0 + (60 * MINUTE))

        assert_equal({ for_you: [], moved: [] }, found)
    end

    def test_the_export_carries_it_when_a_time_is_given
        document = Ledger::Read.ledger(@journal, ADDRESS, since: SINCE)
        found = document[:moved_since]

        assert_equal "2023-11-14T23:14:20+01:00", found[:since]
        assert_equal %w[O2 P1 P3 U1], found[:for_you].map { it[:code] }.sort
        assert_match(/\A2023-11-14T/, found[:moved][0][:at])
        refute Ledger::Read.ledger(@journal, ADDRESS).key?(:moved_since)
    end

    def test_a_ledger_is_unmarked_until_it_is_marked_seen
        assert_nil Ledger::LedgerSeen.at(db, @ledger[:id])
        assert_nil header[:seen_at]
    end

    def test_the_last_mark_is_read_back_per_ledger
        id = @ledger[:id]
        last = T0 + (4 * MINUTE)
        mark(id, T0 + (3 * MINUTE))
        mark(id, last)

        assert_equal last, Ledger::LedgerSeen.at(db, id)
        assert_equal({ id => last }, Ledger::LedgerSeen.all(db))
    end

    def test_the_export_gives_the_last_mark_as_a_time
        mark(@ledger[:id], T0 + (4 * MINUTE))

        assert_equal "2023-11-14T23:17:20+01:00", header[:seen_at]
    end

    def test_a_mark_is_no_ledger_item
        before = [events.size, event_rows.size]
        mark(@ledger[:id], T0 + (3 * MINUTE))

        assert_equal before, [events.size, event_rows.size]
    end

    private

    def header = Ledger::Read.ledger(@journal, ADDRESS)[:ledger]

    def read = Ledger::MovedSince.read(db, snapshot_now, SINCE)

    def for_you = read[:for_you].map { it.values_at(:code, :title, :change) }

    def moved = read[:moved].map { it.values_at(:code, :title, :change) }
end
