# frozen_string_literal: true

require "json"

require_relative "helper"

# `criterion`'s goal: a criterion tied to a goal of its ledger, by default
# the latest goal not done, changed by --goal, shown by `show` and the
# export, and the check that warns of an unmet criterion under a done goal.
class CriterionGoalTest < CommandCase
    REVISION = ["--quote", "do the other thing instead", "--title",
                "The other thing", "--short", "instead", "--date",
                "2026-11-21"].freeze

    def test_the_criterion_a_ledger_starts_with_is_tied_to_its_goal
        assert_equal ["G1"], goals_of
    end

    def test_a_new_criterion_is_tied_to_the_latest_goal
        ok("goal", BETA, *REVISION)
        ok("criterion", BETA, "new", "--text", "docs match")

        assert_equal %w[G1 G2], goals_of
    end

    def test_a_new_criterion_skips_a_goal_that_is_done
        ok("goal", BETA, *REVISION)
        ok("criterion", BETA, "D1", "--met", "seen")
        ok("goal", BETA, "G2", "--done", "shipped")
        ok("criterion", BETA, "new", "--text", "docs match")

        assert_equal %w[G1 G1], goals_of
    end

    def test_a_new_criterion_is_tied_to_none_when_every_goal_is_done
        ok("criterion", BETA, "D1", "--met", "seen")
        ok("goal", BETA, "G1", "--done", "shipped")
        ok("criterion", BETA, "new", "--text", "docs match")

        assert_equal ["G1", nil], goals_of
    end

    def test_goal_ties_a_new_criterion_to_another_goal
        ok("goal", BETA, *REVISION)
        ok("criterion", BETA, "new", "--text", "docs match", "--goal", "G1")

        assert_equal %w[G1 G1], goals_of
    end

    def test_goal_changes_the_goal_of_a_criterion_and_nothing_else
        ok("goal", BETA, *REVISION)
        before = db[:criteria].first.except(:goal_id)
        out = ok("criterion", BETA, "D1", "--goal", "G2")

        assert_equal ["G2"], goals_of
        assert_equal before, db[:criteria].first.except(:goal_id)
        assert_includes out, "- [ ] D1:"
    end

    def test_a_goal_that_is_not_there_is_refused
        assert_refused("criterion", BETA, "D1", "--goal", "G9",
                       "G9 is no goal of the ledger")
        assert_refused("criterion", BETA, "new", "--text", "t", "--goal", "G9",
                       "G9 is no goal of the ledger")
        assert_refused("criterion", BETA, "D1", "--goal", "x",
                       "--goal takes G<n>")
    end

    def test_goal_goes_alone_on_a_criterion
        assert_refused("criterion", BETA, "D1", "--goal", "G1", "--met", "x",
                       "give one of --met, --unmet, --unmark, --text, --goal")
    end

    def test_show_and_the_export_name_the_goal
        assert_includes ok("show", BETA, "D1"), "goal: G1"
        document = JSON.parse(ok("show", BETA, "--json"))

        assert_equal(["G1"], document["criteria"].map { it["goal"] })
    end

    def test_the_help_states_the_default
        out = ok("help", "criterion")

        assert_includes out, "--goal G<n>"
        assert_includes out, "latest goal not done"
    end

    def test_check_warns_of_an_unmet_criterion_under_a_done_goal
        ok("goal", BETA, *REVISION)
        ok("criterion", BETA, "D1", "--met", "seen")
        ok("criterion", BETA, "new", "--text", "docs match")
        ok("criterion", BETA, "D2", "--goal", "G1")
        ok("goal", BETA, "G1", "--done", "shipped")
        out = ok("check", BETA)

        assert_includes out, "criterion-goal-done"
        assert_includes out, "D2 unmet, but G1 is done"
        assert_equal 0, cli("check", BETA).first
    end

    def test_check_is_quiet_once_the_criterion_is_met
        ok("criterion", BETA, "D1", "--met", "seen")
        ok("goal", BETA, "G1", "--done", "shipped")

        refute_includes ok("check", BETA), "but G1 is done"
    end

    private

    # The goal of each criterion, by D number.
    def goals_of
        goals = db[:goals].to_hash(:id, :n)
        db[:criteria].order(:n).select_map(:goal_id).map do |id|
            "G#{goals[id]}" if id
        end
    end
end
