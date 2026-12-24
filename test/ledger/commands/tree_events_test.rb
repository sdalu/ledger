# frozen_string_literal: true

require_relative "tree_case"

# What changing a parent records and leaves: the events, the same parent
# again, a refusal, a dry run, undo.
class TreeEventsTest < TreeCase
    def test_a_parent_changed_is_re_parented_and_none_takes_it_off
        goal_step
        piece_new("outer", "--parent", "G1", "--next", "a")
        piece_new("inner", "--parent", "G1")
        ok("piece", BETA, "P2", "--parent", "P1")

        assert_equal "P1", parent_of("P2")
        ok("piece", BETA, "P2", "--parent", "none")

        assert_nil parent_of("P2")
        assert_equal ["threads.opened", "threads.opened",
                      "threads.re-parented", "threads.re-parented"],
                     threads_rows.map(&:first)
    end

    def test_the_same_parent_again_is_no_event
        goal_step
        piece_new("child", "--parent", "G1")
        ok("piece", BETA, "P1", "--parent", "G1")

        assert_equal 1, threads_rows.size
        assert_equal 1, parents
    end

    def test_a_refused_parent_leaves_the_journal_as_it_was
        piece_new("child")

        assert_refused("piece", BETA, "P1", "--parent", "G1", "next step")
        assert_equal 0, parents
    end

    def test_a_dry_run_records_no_event
        goal_step
        ok("piece", BETA, "new", "--title", "a child", *ROUTE, "--parent",
           "G1", "--dry-run")

        assert_empty threads_rows
        assert_equal 0, parents
    end

    def test_undo_takes_the_parent_back
        goal_step
        piece_new("child", "--parent", "G1")
        ok("undo", BETA)

        assert_equal 0, parents
        assert_equal 0, db[:pieces].count
    end
end
