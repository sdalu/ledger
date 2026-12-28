# frozen_string_literal: true

require "test_helper"

# The ids of the changes the watcher saw, and what a client holding one
# is sent.
class ChangeLogTest < Minitest::Test
    def setup
        @log = LedgerViewer::ChangeLog.new(boot: "b")
    end

    def test_a_change_has_an_id_that_counts
        first = add("a")
        second = add("b")

        assert_equal %w[b-1 b-2], [first.id, second.id]
        assert_equal "b-2", @log.last_id
    end

    def test_a_client_is_sent_what_follows_its_id
        add("a")
        add("b")
        add("c")

        assert_equal %w[b c], @log.after("b-1").map(&:ledger)
        assert_empty @log.after("b-3")
    end

    def test_an_id_of_another_log_or_from_the_future_is_not_resumable
        add("a")

        assert_nil @log.after("x-1")
        assert_nil @log.after("b-9")
        assert_nil @log.after("nonsense")
    end

    def test_an_id_older_than_what_is_kept_is_not_resumable
        (LedgerViewer::ChangeLog::SIZE + 3).times { add("a") }

        assert_nil @log.after("b-1")
        refute_nil @log.after("b-5")
    end

    private

    def add(ledger) = @log.add(ledger:, version: 1, changed: [], stamp: "s")
end
