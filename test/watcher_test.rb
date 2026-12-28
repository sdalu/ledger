# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"

# The one reader of the live ledgers for every open stream: what it tells
# each ledger that moved, that it keeps going when a read fails, and that
# it stops.
class WatcherTest < ViewerTest
    include LedgerFixture

    ROUTE = ["--route", "sonnet, effort: low"].freeze

    def setup
        super
        @said = []
        @watcher = LedgerViewer::Watcher.new(app.settings.ledgers,
                                             period: 0.05,
                                             say: say)
    end

    def teardown
        @watcher.stop
        super
    end

    def test_a_ledger_that_moved_is_told_with_the_items_its_events_touched
        moved = told do
            ledger("fact", "the spec says so — https://x.org/s")
            ledger("piece", "new", "--title", "write the lexer", *ROUTE)
        end

        assert_equal [@lid], moved.map(&:ledger)
        assert_equal %w[F1 P1], moved.first.changed
    end

    def test_a_piece_row_changed_names_the_piece
        ledger("piece", "new", "--title", "write the lexer", *ROUTE)
        moved = told { ledger("piece", "P1", "--title", "write the parser") }

        assert_includes moved.first.changed, "P1"
    end

    def test_a_row_that_hangs_off_a_piece_names_the_piece
        ledger("piece", "new", "--title", "write the lexer", *ROUTE)
        id = @journal.db[:pieces].where(n: 1).get(:id)
        row = { tbl: "piece_briefs", before: nil,
                after: JSON.generate("piece_id" => id) }
        owned = []

        assert_nil LedgerViewer::ChangedItems.direct(row, owned)
        assert_equal ["P1"],
                     LedgerViewer::ChangedItems.numbered(@journal.db, owned)
    end

    def test_nothing_is_told_while_nothing_moves
        mailbox, = @watcher.subscribe
        @watcher.tick

        assert_empty mailbox.take
    end

    def test_a_ledger_closed_is_told_with_no_version
        mailbox, = @watcher.subscribe
        @journal.db[:ledgers].where(id: @journal.ledger(@ledger)[:id])
                .update(closed_at: 1)
        @watcher.tick
        gone = mailbox.take.find { it.ledger == @lid }

        assert_nil gone.version
        assert_empty gone.changed
    end

    def test_a_tick_that_raises_is_said_and_the_next_one_runs
        calls = Queue.new
        watcher = LedgerViewer::Watcher.new(failing_once(calls), period: 0.02,
                                                                 say: say)
        watcher.start
        4.times { calls.pop(timeout: 5) }
        watcher.stop

        assert_equal ["ledger-viewer: watcher: RuntimeError: journal busy"],
                     @said
    end

    def test_it_stops_cleanly
        @watcher.start
        thread = @watcher.instance_variable_get(:@thread)
        @watcher.stop

        refute_predicate thread, :alive?
    end

    private

    def say = -> { @said << it }

    # The mailbox's items once WRITE is made and the watcher has read.
    def told
        mailbox, = @watcher.subscribe
        yield
        @watcher.tick
        mailbox.take
    end

    # A ledgers list that answers [], raises at its second read, and puts
    # a mark in CALLS at each.
    def failing_once(calls)
        ledgers = Object.new
        reads = 0
        ledgers.define_singleton_method(:all) do
            reads += 1
            calls << reads
            raise "journal busy" if reads == 2

            []
        end
        ledgers
    end
end
