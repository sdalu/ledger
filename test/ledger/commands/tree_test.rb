# frozen_string_literal: true

require_relative "tree_case"

# The parent edge: what gives it, what refuses it, the events it records.
class TreeTest < TreeCase
    def test_a_child_is_opened_under_a_parent_with_a_next_step
        goal_step
        piece_new("child", "--parent", "G1")

        assert_equal "G1", parent_of("P1")
        assert_equal 1, parents
        assert_equal [["threads.opened", "P1", "under G1"]], threads_rows
    end

    def test_a_piece_under_a_piece_takes_the_parents_doing_or_plan
        piece_new("outer", "--plan", "do the outer")
        piece_new("inner", "--parent", "P1")

        assert_equal "P1", parent_of("P2")
    end

    def test_a_child_is_refused_a_parent_with_no_next_step
        assert_refused("piece", BETA, "new", "--title", "child", *ROUTE,
                       "--parent", "G1", "give G1 a next step first: --next")
    end

    def test_a_piece_with_no_step_of_its_own_gets_no_child_either
        piece_new("outer")

        assert_refused("piece", BETA, "new", "--title", "inner", *ROUTE,
                       "--parent", "P1", "give P1 a next step first: --next")
    end

    def test_the_gate_is_for_threads_not_for_noticed_lines
        piece_new("outer")
        ok("noticed", BETA, "seen from here", "--parent", "P1")

        assert_equal "P1", parent_of("Z1")
    end

    def test_a_loop_is_refused
        goal_step
        piece_new("one", "--parent", "G1", "--next", "a")
        piece_new("two", "--parent", "P1", "--next", "b")

        assert_refused("piece", BETA, "P1", "--parent", "P2", "under itself")
        assert_refused("piece", BETA, "P1", "--parent", "P1", "under itself")
    end

    def test_a_parent_of_another_ledger_is_refused
        other = "/work/gamma/LEDGER.md"
        ok("new", other, *GOAL)
        3.times { ok("piece", other, "new", "--title", "a piece", *ROUTE) }
        goal_step

        assert_refused("piece", BETA, "new", "--title", "a piece", *ROUTE,
                       "--parent", "P3", "--parent P3: no such item")
    end

    def test_a_dropped_parent_is_refused
        piece_new("gone", "--next", "never", "--status", "dropped")

        assert_refused("piece", BETA, "new", "--title", "a piece", *ROUTE,
                       "--parent", "P1", "P1 is dropped")
    end

    def test_an_obsolete_parent_is_refused
        piece_new("kept", "--next", "x")
        piece_new("new one", "--next", "y")
        ok("piece", BETA, "P1", "--status", "obsolete", "--obsoleted-by", "P2")

        assert_refused("piece", BETA, "new", "--title", "a later piece",
                       *ROUTE, "--parent", "P1", "P1 is obsolete")
    end

    def test_only_a_goal_piece_or_question_is_a_parent
        ok("noticed", BETA, "a line")

        assert_refused("noticed", BETA, "a piece", "--parent", "Z1",
                       "--parent takes G<n>, P<n>, O<n> or none")
    end

    def test_a_goal_can_sit_under_a_goal
        goal_step
        ok("goal", BETA, "--quote", "and a second goal which is a part of it",
           "--title", "Part", "--short", "a part", "--parent", "G1")

        assert_equal "G1", parent_of("G2")
    end
end
