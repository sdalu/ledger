# frozen_string_literal: true

require_relative "thread_flags_case"

# Three of the thread rules and the edge of each threshold: an unopened
# thread untouched for 14 days, a goal with more than three side goals,
# a thread untouched for 7 days with live threads under it.
class ThreadFlagsRulesTest < ThreadFlagsCase
    def test_a_noticed_line_untouched_for_14_days_is_listed_for_a_drop
        ok("noticed", BETA, "the old header wraps")
        age_noticed(1, 14 * DAY)

        assert_equal [%w[unopened-untouched Z1]], flagged
    end

    def test_a_noticed_line_one_millisecond_short_of_14_days_is_not
        ok("noticed", BETA, "the old header wraps")
        age_noticed(1, (14 * DAY) - 1)

        assert_empty flagged
    end

    def test_a_planned_piece_is_unopened_too
        piece_new("a plan nobody started")
        age_piece(1, 14 * DAY)

        assert_equal [%w[unopened-untouched P1]], flagged
    end

    def test_a_piece_that_was_started_is_not_unopened
        piece_new("started", "--status", "out", "--session", "s1")
        age_piece(1, 30 * DAY)

        assert_empty flagged
    end

    def test_a_retired_noticed_line_is_no_longer_listed
        ok("noticed", BETA, "the old header wraps")
        ok("retire", BETA, "Z1", "--why", "not worth it")
        age_noticed(1, 30 * DAY)

        assert_empty flagged
    end

    def test_a_goal_with_three_side_goals_is_not_flagged
        sides(3)

        assert_empty refs("side-goals")
    end

    def test_a_goal_with_four_side_goals_is_flagged_with_the_count
        sides(4)

        assert_equal ["G1"], refs("side-goals")
        text = Ledger::Derive.read(db, snapshot).flags
                             .find { it.rule == "side-goals" }.text
        assert_includes text, "4 side goals"
    end

    def test_a_side_goal_marked_done_is_not_counted
        sides(4)
        ok("goal", BETA, "G2", "--done", "it is done")

        assert_empty refs("side-goals")
    end

    def test_a_revised_goal_block_is_a_revision_not_a_side_goal
        goal_step
        4.times do
            ok("goal", BETA, "--quote", "the same goal said again",
               "--title", "Build the thing", "--short", "build it")
        end

        assert_empty refs("side-goals")
    end

    def test_a_thread_untouched_for_7_days_with_a_live_thread_under_it
        piece_new("outer", "--next", "build it")
        piece_new("inner", "--parent", "P1")
        age_piece(1, 7 * DAY)

        assert_equal [%w[thread-untouched P1]], flagged
    end

    def test_a_thread_one_millisecond_short_of_7_days_is_not_flagged
        piece_new("outer", "--next", "build it")
        piece_new("inner", "--parent", "P1")
        age_piece(1, (7 * DAY) - 1)

        assert_empty flagged
    end

    def test_a_thread_untouched_with_every_thread_under_it_settled_is_not
        piece_new("outer", "--next", "build it")
        piece_new("inner", "--parent", "P1")
        ok("piece", BETA, "P2", "--status", "verified", "--verified-by", "me",
           "--evidence", "seen")
        age_piece(1, 8 * DAY)

        assert_empty flagged
    end

    def test_an_untouched_thread_with_nothing_under_it_is_not
        piece_new("alone", "--next", "build it", "--status", "out",
                  "--session", "s1")
        age_piece(1, 30 * DAY)

        assert_empty flagged
    end
end
