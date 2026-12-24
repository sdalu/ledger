# frozen_string_literal: true

require "test_helper"
require_relative "support/thread_readings"
require_relative "support/threads_parents_fixture"

# The threads tree with parents: an item hangs under the parent the
# ledger gives it, at its real depth; one with none stays under a goal,
# as before. On small readings and on the parents fixture's ledger.
class ThreadsTreeParentsTest < Minitest::Test
    include ThreadReadings

    FIXTURE = lambda do
        dir = Dir.mktmpdir("threads-parents", SANDBOX)
        journal = Fixture.journal(dir)
        address = File.join(dir, "threads", ".claude", "LEDGER.md")
        ThreadsParentsFixture.build(journal, address)
        ledgers = LedgerViewer::Ledgers.new(journal)
        entry = ledgers.find(LedgerViewer::Ledgers.url_id(address))
        [Reading.new(ledgers.read(entry)), ledgers.threads_facts(entry)]
    end

    def self.built = @built ||= FIXTURE.call

    def built = Tree.new(*self.class.built)

    GOALS = [{ "id" => "G1", "title" => "one", "done" => false },
             { "id" => "G2", "title" => "two", "done" => false }].freeze

    def test_a_parent_edge_wins_over_the_goal_of_the_criterion
        tree = Tree.new(reading(goals: GOALS, pieces: [piece("P1", for: %w[D1]),
                                                       piece("P2")],
                                tree: [fields("P2", parent: "P1")]),
                        criterion_goal: { "D1" => "G2" })

        under = %w[P1 P2].map { tree[it].parent }
        given = %w[P1 P2].map { tree[it].parented }

        assert_equal %w[G2 P1], under
        assert_equal [false, true], given
    end

    def test_an_item_with_no_edge_stays_under_the_first_goal
        tree = Tree.new(reading(goals: GOALS, pieces: [piece("P1")],
                                questions: [question("O1")]))

        under = %w[P1 O1].map { tree[it].parent }
        given = %w[P1 O1].map { tree[it].parented }

        assert_equal %w[G1 G1], under
        assert_equal [false, false], given
    end

    def test_the_next_step_and_the_return_point_come_from_the_ledger
        tree = Tree.new(reading(
                            pieces: [piece("P1", plan: "from the plan"),
                                     piece("P2", plan: "from the plan")],
                            tree: [fields("P1", step: "its own", back: "here")]
                        ))

        assert_equal ["its own", "here"],
                     [tree["P1"].next_step, tree["P1"].return_point]
        assert_equal ["from the plan", nil],
                     [tree["P2"].next_step, tree["P2"].return_point]
    end

    def test_a_goal_under_a_goal_is_no_root
        tree = Tree.new(reading(goals: GOALS, pieces: [piece("P1")],
                                tree: [fields("G2", parent: "G1")]))

        assert_equal %w[G1], tree.roots.map(&:id)
        assert_equal %w[G1 G2], tree.path("G2").map(&:id)
    end

    def test_the_first_root_goal_is_the_stopgap_parent
        tree = Tree.new(reading(goals: GOALS, pieces: [piece("P1")],
                                tree: [fields("G1", parent: "G2")]))

        assert_equal "G2", tree["P1"].parent
    end

    def test_three_levels_below_a_goal
        assert_equal %w[G2 P13 P14 P15],
                     built.path("P15").map(&:id)
    end

    def test_the_outline_lists_a_child_straight_after_its_parent
        ids = built.nodes.map(&:id)

        assert_equal %w[G2 P13], ids.values_at(ids.index("G2"),
                                               ids.index("G2") + 1)
        assert_equal %w[P14 P15], ids.values_at(ids.index("P14"),
                                                ids.index("P14") + 1)
    end

    def test_a_re_parented_piece_stands_under_its_last_parent
        tree = built

        assert_equal "P13", tree["P9"].parent
        assert_includes tree["P13"].children, "P9"
        refute_includes tree["P14"].children, "P9"
        refute_includes tree["G1"].children, "P9"
    end

    def test_the_items_without_a_parent_are_still_under_the_first_goal
        tree = built
        under = tree.children(tree["G1"])

        assert_equal 15, under.length
        assert(under.none?(&:parented))
        assert_equal %w[P1 P12 O1], under.values_at(0, 10, 11).map(&:id)
    end

    def test_a_noticed_line_goes_under_its_parent
        node = built["Z3"]

        assert_equal ["P13", true], [node.parent, node.parented]
    end

    def test_the_fields_of_the_fixtures_items
        node = built["P13"]

        assert_equal ["write the rules", "back at the tidy goal", true],
                     [node.next_step, node.return_point, node.parented]
        assert_equal "G2", node.parent
    end

    def test_the_page_document_carries_the_parent_flag_and_the_return_point
        node = LedgerViewer::Render::ThreadsPage.node(built["P14"])

        assert_equal [true, "P13, once the rules are in", "run the browsers"],
                     node.values_at(:parented, :ret, :next)
    end
end
