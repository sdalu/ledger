# frozen_string_literal: true

require "test_helper"

# What a page derives from a ledger's rows, kept one value per ledger.
class MemoTest < Minitest::Test
    Entry = Struct.new(:ledger_id, :version)

    def setup
        @now = 0
        @memo = LedgerViewer::Memo.new(clock: -> { @now })
        @made = []
    end

    def fetch(entry, slot = :a, extra = nil)
        @memo.of(entry, slot, extra) do
            @made << [entry.ledger_id, slot]
            { "text" => +"made" }
        end
    end

    def test_a_value_is_made_once_for_a_version
        entry = Entry.new(1, 7)
        2.times { fetch(entry) }

        assert_equal [[1, :a]], @made
    end

    def test_a_new_version_replaces_the_value_and_the_old_is_not_kept
        fetch(Entry.new(1, 7))
        fetch(Entry.new(1, 8))
        fetch(Entry.new(1, 8))

        assert_equal [[1, :a], [1, :a]], @made
        assert_equal 1, @memo.size
    end

    def test_a_ledger_does_not_move_another
        fetch(Entry.new(1, 7))
        fetch(Entry.new(2, 3))
        fetch(Entry.new(2, 4))
        fetch(Entry.new(1, 7))

        assert_equal [[1, :a], [2, :a], [2, :a]], @made
    end

    def test_a_slot_is_made_again_with_its_extra_key
        entry = Entry.new(1, 7)
        fetch(entry, :moved, 1)
        fetch(entry, :moved, 1)
        fetch(entry, :moved, 2)
        fetch(entry, :other)

        assert_equal [[1, :moved], [1, :moved], [1, :other]], @made
    end

    def test_a_value_is_good_for_the_minute_only
        entry = Entry.new(1, 7)
        [0, 59_999, 60_000].each do |at|
            @now = at
            fetch(entry)
        end

        assert_equal 2, @made.length
    end

    def test_keep_drops_the_ledgers_not_listed
        [1, 2, 3].each { fetch(Entry.new(it, 1)) }
        @memo.keep([1, 3])

        assert_equal 2, @memo.size
    end

    def test_a_value_is_frozen_all_through
        value = fetch(Entry.new(1, 7))

        assert_predicate value, :frozen?
        assert_predicate value["text"], :frozen?
    end

    def test_threads_may_fetch_at_once
        entry = Entry.new(1, 7)
        values = Array.new(8) { Thread.new { fetch(entry) } }.map(&:value)

        assert_equal ["made"], values.map { it["text"] }.uniq
        assert_equal 1, @memo.size
    end
end
