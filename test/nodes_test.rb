# frozen_string_literal: true

require "test_helper"
require_relative "support/counted_calls"
require_relative "support/ledger_fixture"

# The node of each ledger, kept while the ledger's entry has its version
# and made again with the next event or the next minute.
class NodesTest < Minitest::Test
    include CountedCalls
    include LedgerFixture

    def setup
        @dir = Dir.mktmpdir("rail", SANDBOX)
        @journal = Fixture.journal(@dir)
        @ledgers = LedgerViewer::Ledgers.new(@journal)
        super
        @nodes = LedgerViewer::Render::Nodes.new(@ledgers)
    end

    def teardown
        @journal.close
        FileUtils.rm_rf(@dir)
    end

    # A second question, with options of its own.
    def ask_again
        ledger("ask", "which colour?", "--title", "Which colour",
               "--problem", "two", "--risk", "5/10 — meh",
               "--choices", "C = red; warm | D = blue; cold",
               "--recommend", "C, warm", "--no-picture", "a choice of words")
    end

    def test_an_unchanged_ledger_is_not_read_again
        @nodes.of(@ledgers.all)
        count = calls_of(@ledgers, :read) do
            3.times { @nodes.of(@ledgers.all) }
        end

        assert_equal 0, count
    end

    def test_a_change_to_the_ledger_changes_its_node
        before = @nodes.of(@ledgers.all).first
        ask_again
        after = @nodes.of(@ledgers.all).first

        assert_operator after.figures.waiting, :>, before.figures.waiting
    end

    def test_a_change_to_one_ledger_leaves_the_node_of_another
        Fixture.ledger(@journal, Fixture.alpha(@dir), project: "alpha")
        first, other = @nodes.of(@ledgers.all)
        ask_again
        again = @nodes.of(@ledgers.all)

        assert_same other, again.last
        refute_equal first, again.first
    end

    def test_a_kept_node_is_good_for_the_minute_only
        now = 0
        memo = LedgerViewer::Memo.new(clock: -> { now })
        ledgers = LedgerViewer::Ledgers.new(@journal, memo:)
        count = calls_of(ledgers, :read) do
            [0, 59_999, 60_000].each do |at|
                now = at
                LedgerViewer::Render::Nodes.new(ledgers).of(ledgers.all)
            end
        end

        assert_equal 2, count
    end
end
