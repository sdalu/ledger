# frozen_string_literal: true

require "test_helper"
require_relative "support/counted_calls"
require_relative "support/ledger_fixture"

# The pages over a Memo whose clock the test holds: a write to a ledger
# changes what the next request draws, a write to another leaves it, and
# the clock's part is worked out per request.
module MemoWorld
    include CountedCalls
    include LedgerFixture

    ASK = ["which colour?", "--title", "Which colour", "--problem", "two",
           "--risk", "5/10 — meh", "--choices",
           "C = red; warm | D = blue; cold", "--recommend", "C, warm",
           "--no-picture", "a choice of words"].freeze

    def setup
        @dir = Dir.mktmpdir("memo", SANDBOX)
        @journal = Fixture.journal(@dir)
        clocks
        super
        @renderer = LedgerViewer::Render::Renderer.new(
            Fixture.config(@dir), @ledgers, clock: -> { @base + @shift }
        )
        @other = File.join(@dir, "delta/.claude/LEDGER.md")
        LedgerCommands.run(@journal, "new", @other, *GOAL)
    end

    # The memo's clock (@now, seconds) and the pages' (@base + @shift).
    def clocks
        @now = 0
        @shift = 0
        @base = Time.now
        memo = LedgerViewer::Memo.new(clock: -> { @now * 1000 })
        @ledgers = LedgerViewer::Ledgers.new(@journal, memo:)
    end

    def teardown
        @journal.close
        FileUtils.rm_rf(@dir)
    end

    def index = @renderer.index(@ledgers.all, "t")

    def page
        entries = @ledgers.all
        @renderer.threads(entries, entries.find { it.id == @lid }, "t")
    end

    def ledger_id(path) = @ledgers.all.find { it.path == path }.ledger_id
end

class LedgerMemoTest < Minitest::Test
    include MemoWorld

    def test_a_write_to_a_ledger_changes_what_the_next_request_draws
        before = index
        page
        ledger("ask", *ASK)

        refute_equal before, index
        assert_includes page, "Which colour"
    end

    def test_a_write_to_a_ledger_does_not_make_another_ledger_again
        index
        reads = []
        original = @ledgers.method(:read)
        @ledgers.define_singleton_method(:read) do |entry|
            original.call(entry).tap { reads << entry.ledger_id }
        end
        ledger("ask", *ASK)
        index

        assert_equal [ledger_id(@ledger)], reads
    end

    def test_an_unchanged_ledger_is_read_from_the_journal_once
        count = calls_of(Ledger::Read, :ledger) do
            3.times { index }
            3.times { page }
        end

        assert_equal 2, count
    end

    def test_a_mark_seen_changes_what_moved_without_an_event
        index
        moved = -> { @ledgers.derived.moved(@ledgers.all).values }
        before = moved.call
        Ledger::ThreadsEvents.record(
            mechanism: "page", event: "ledger-seen", session: "viewer:alice",
            ledger_id: ledger_id(@ledger), path: @journal.path, err: nil
        )

        assert_equal [nil, nil], before
        assert_equal 1, moved.call.compact.length
    end

    def test_a_ledger_that_leaves_the_list_leaves_the_memo
        index
        assert_equal 2, @ledgers.derived.memo.size
        ledger("close", "--abandon")
        @ledgers.all

        assert_equal 1, @ledgers.derived.memo.size
    end

    def test_a_closed_ledger_is_kept_with_the_closed_list
        ledger("close", "--abandon")
        2.times { @renderer.closed_index }
        count = calls_of(Ledger::Read, :ledger) { @renderer.closed_index }

        assert_equal 0, count
    end
end

# What the clock changes is worked out for each request.
class LedgerMemoClockTest < Minitest::Test
    include MemoWorld

    AGE = %r{<span data-age>([^<]*)</span>}

    def test_an_age_moves_without_a_write
        @shift = 3600
        first = index.scan(AGE)
        @shift = 3 * 86_400
        count = calls_of(Ledger::Read, :ledger) { @later = index.scan(AGE) }

        assert_equal 0, count
        refute_equal first, @later
    end

    def test_what_time_alone_changes_is_made_again_with_the_minute
        index
        count = calls_of(Ledger::Read, :ledger) do
            @now = 61
            index
        end

        assert_equal 2, count
    end
end

# The statements of a request: a count that stays as the ledgers grow.
class LedgerMemoStatementsTest < Minitest::Test
    include MemoWorld

    # What counts the statements a connection logs.
    class Counter
        attr_reader :count

        def initialize = @count = 0

        def info(_message = nil) = @count += 1

        def method_missing(*) = nil

        def respond_to_missing?(*) = true
    end

    # How many statements the journal's connection ran in the block.
    def statements
        counter = Counter.new
        @journal.db.loggers << counter
        @journal.db.sql_log_level = :info
        yield
        @journal.db.loggers.delete(counter)
        counter.count
    end

    def counts = [statements { index }, statements { page }]

    def more(count)
        count.times do |n|
            LedgerCommands.run(@journal, "new",
                               File.join(@dir, "more#{n}/.claude/LEDGER.md"),
                               *GOAL)
        end
    end

    def test_the_statements_of_a_request_do_not_grow_with_the_ledgers
        counts
        few = counts
        more(3)
        counts

        assert_equal few, counts
    end
end

# The routes read the list of live ledgers once and hand it down.
class LedgerListOnceTest < ViewerTest
    include CountedCalls

    def test_a_page_reads_the_list_of_ledgers_once
        sign_in
        ledgers = app.settings.ledgers
        lid = ledgers.all.first.id
        ["/", "/l/#{lid}", "/l/#{lid}/why/P1"].each do |path|
            count = calls_of(ledgers, :all) { https path }

            assert_equal 1, count, path
        end
    end
end
