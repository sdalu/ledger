# frozen_string_literal: true

require "test_helper"
require_relative "support/counted_calls"

# A ledger's document read from the journal once while the ledger has no
# new event, and made again with the next event or after the term.
class DocumentsKeptTest < Minitest::Test
    include CountedCalls

    def setup
        @dir = Dir.mktmpdir("kept", SANDBOX)
        @journal = Fixture.journal(@dir)
        @address = Fixture.alpha(@dir)
        Fixture.ledger(@journal, @address, project: "alpha")
        @ledgers = LedgerViewer::Ledgers.new(@journal)
        @entry = @ledgers.all.first
    end

    def teardown = @journal.close

    def test_a_ledger_without_a_new_event_is_read_from_the_journal_once
        count = calls_of(Ledger::Read, :ledger) do
            3.times { @ledgers.read(@entry) }
        end

        assert_equal 1, count
    end

    def test_an_event_makes_the_document_again
        before = @ledgers.read(@entry)
        count = calls_of(Ledger::Read, :ledger) do
            Ledger::Write.run(@journal, @address, "touch", []) { nil }
            @ledgers.read(@ledgers.all.first)
        end

        assert_equal 1, count
        assert_equal 1, before["schema"]
    end

    def test_each_reader_has_a_document_of_its_own
        @ledgers.read(@entry)["ledger"]["stale_since"] = "written into"

        assert_nil @ledgers.read(@entry)["ledger"]["stale_since"]
    end

    def test_the_kept_text_is_good_for_the_term_only
        now = 0
        kept = LedgerViewer::DocumentsKept.new(@journal, term: 1000,
                                                         clock: -> { now })
        count = calls_of(Ledger::Read, :ledger) do
            [0, 999, 1000].each do |at|
                now = at
                kept.text(@entry.ledger_id)
            end
        end

        assert_equal 2, count
    end
end
