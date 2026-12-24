# frozen_string_literal: true

require_relative "helper"
require "stringio"
require "ledger/threads_events"

# The recorder of the threads mechanisms' events: one row of kind
# `threads` in the journal of the caller, under MECHANISM.EVENT; an
# unknown event or a broken journal refused with a line, never raised.
class ThreadsEventsTest < JournalTest
    Events = Ledger::ThreadsEvents

    def rows = db[:outcomes].order(:id).all

    def test_a_row_lands_in_the_journal_it_was_given
        ok = Events.record(mechanism: "asks", event: "read-page", ref: "O3",
                           detail: "1200", path: @journal.path,
                           address: Ledger::Address.parse(ADDRESS),
                           session: "s7")

        assert ok
        got = rows.map do |row|
            row.values_at(:kind, :rule, :ref, :detail, :session, :ledger_id)
        end
        assert_equal [["threads", "asks.read-page", "O3", "1200", "s7",
                       @ledger[:id]]], got
    end

    def test_the_ledger_may_be_named_by_its_id
        Events.record(mechanism: "polls", event: "remains-typed",
                      path: @journal.path, ledger_id: @ledger[:id])

        ids = rows.map { it[:ledger_id] }
        assert_equal [@ledger[:id]], ids
    end

    def test_the_row_goes_to_the_path_not_to_the_environment
        other = Ledger::Journal.open(File.join(@dir, "other", "journal.db"))
        Events.record(mechanism: "triggers", event: "picked",
                      path: other.path)

        assert_equal 1, other.db[:outcomes].count
        assert_equal 0, db[:outcomes].count
        other.close
    end

    def test_a_ref_that_is_no_item_goes_to_the_detail
        Events.record(mechanism: "threads", event: "opened", ref: "T4",
                      detail: "from O1", path: @journal.path)

        got = rows.map { it.values_at(:ref, :detail) }
        assert_equal [[nil, "ref T4; from O1"]], got
    end

    def test_an_unknown_event_is_refused_with_a_line
        err = StringIO.new
        ok = Events.record(mechanism: "asks", event: "bogus",
                           path: @journal.path, err:)

        refute ok
        assert_empty rows
        assert_includes err.string, "asks.bogus"
    end

    def test_a_broken_journal_never_raises
        broken = File.join(@dir, "broken.db")
        File.write(broken, "not a database")
        err = StringIO.new
        ok = Events.record(mechanism: "asks", event: "answered",
                           path: broken, err:)

        refute ok
        assert_includes err.string, "outcome not recorded"
    end

    def test_no_journal_file_writes_nothing
        ok = Events.record(mechanism: "asks", event: "answered",
                           path: File.join(@dir, "none.db"), err: nil)

        refute ok
    end

    def test_every_acted_event_is_an_event_of_its_mechanism
        Events::MECHANISMS.each do |name, mechanism|
            assert_empty mechanism.acted - mechanism.events, name
        end
    end

    def test_split_names_a_known_rule_only
        assert_equal %w[asks read-word], Events.split("asks.read-word")
        assert_nil Events.split("asks.nothing")
        assert_nil Events.split("nothing")
    end
end
