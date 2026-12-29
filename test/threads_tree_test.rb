# frozen_string_literal: true

require "test_helper"
require_relative "support/thread_readings"
require_relative "support/threads_fixture"

# The ledger as a tree of threads: the roots, what hangs under which
# goal, the order, the times and where the session is, on the fixture's
# ledger and on small readings.
class ThreadsTreeTest < Minitest::Test
    include ThreadReadings

    # The fixture's ledger, built once: its reading and its facts.
    FIXTURE = lambda do
        dir = Dir.mktmpdir("threads", SANDBOX)
        journal = Fixture.journal(dir)
        address = File.join(dir, "threads", ".claude", "LEDGER.md")
        ThreadsFixture.build(journal, address)
        ledgers = LedgerViewer::Ledgers.new(journal)
        entry = ledgers.find(LedgerViewer::Ledgers.url_id(address))
        [Reading.new(ledgers.read(entry)), ledgers.threads_facts(entry)]
    end

    def self.built = @built ||= FIXTURE.call

    def built = Tree.new(*self.class.built)

    def test_the_goals_are_the_roots
        tree = built

        assert_equal %w[G1 G2], tree.roots.map(&:id)
        assert_empty tree["G2"].children
        assert_equal %w[G1 P2], tree.path("P2").map(&:id)
    end

    def test_the_rest_hangs_under_the_first_goal
        tree = built
        under = tree.children(tree["G1"]).map(&:id)

        assert_equal %w[P1 P12 O1 Z2], under.values_at(0, 11, 12, 16)
        assert_equal 17, under.length
    end

    def test_the_nodes_are_in_the_outlines_order
        ids = built.nodes.map(&:id)

        assert_equal %w[G1 G2], [ids.first, ids.last]
        assert_equal ids.length, ids.uniq.length
    end

    def test_every_state_the_fixture_holds
        want = { "G1" => :done, "G2" => :live, "P1" => :unopened,
                 "P2" => :live, "P3" => :parked, "P4" => :waiting,
                 "P5" => :waiting, "P6" => :done, "P7" => :dropped,
                 "P8" => :live, "P9" => :unopened, "P10" => :waiting,
                 "P11" => :done, "P12" => :live, "O1" => :waiting,
                 "O2" => :done, "O3" => :waiting, "Z1" => :unopened,
                 "Z2" => :unopened }

        assert_equal(want, built.nodes.to_h { [it.id, it.state] })
    end

    def test_the_waiting_nodes
        assert_equal %w[P4 P5 P10 O1 O3], built.waiting.map(&:id)
    end

    def test_the_noticed_lines_carry_their_row_ids
        noticed = built.nodes.select { it.kind == :noticed }

        assert_equal %w[Z1 Z2], noticed.map(&:id)
    end

    def test_the_fixtures_here_is_the_item_written_last
        assert_equal "P2", built.here.id
    end

    def test_the_times_are_the_first_and_last_write
        node = built["P2"]

        assert_kind_of Time, node.opened
        assert_operator node.touched, :>=, node.opened
        assert_nil tree_of["G1"].opened
    end

    def test_where_the_session_is_comes_from_the_facts
        facts = Tree::Facts.new(noticed: [], times: {}, here: "P2")
        tree = Tree.new(reading(pieces: [piece("P1"), piece("P2")]), facts)

        assert_equal %w[P2 P2], [tree.here.id, tree.default.id]
        assert_equal "G1", tree_of.default.id
    end

    def test_a_write_of_the_viewer_is_not_where_the_session_is
        rows = [{ tbl: "pieces", row_id: 1, at: 1000, actor: "session:a" },
                { tbl: "goals", row_id: 1, at: 2000, actor: "viewer:alice" }]
        ids = { ["pieces", 1] => "P1", ["goals", 1] => "G1" }

        assert_equal "P1", LedgerViewer::ThreadsFacts.here(rows, ids)
        assert_nil LedgerViewer::ThreadsFacts.here([rows.last], ids)
    end

    def test_a_title_is_one_line_and_cut_when_long
        title = "a\n  b #{"x" * 200}"
        node = tree_of(pieces: [piece("P1", title:)])["P1"]

        assert_operator node.title.length, :<=, 140
        assert_equal "a b x", node.title[0, 5]
    end

    def test_a_ledger_without_a_goal_roots_its_items
        tree = tree_of(goals: [], pieces: [piece("P1")])

        assert_equal %w[P1], tree.roots.map(&:id)
    end
end
