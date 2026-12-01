# frozen_string_literal: true

require "json"

require_relative "ask_test"

# `ask PATH O<n> --recommend "LABEL, why" --reason TEXT`: an open
# question's recommendation changed, validated as at filing, with its
# reason and the recommendation it replaced on the question.
class AskRecommendTest < AskCase
    CHOICES = "a = x; c | b = y; d"

    def setup
        super
        ask("--choices", CHOICES, "--recommend", "a, first", "--no-picture",
            "w")
    end

    def move(rec = "b, second", reason: "the rxinfo is gone")
        ok("ask", BETA, "O1", "--recommend", rec, "--reason", reason)
    end

    def moved
        question.values_at(:recommend, :recommend_was, :recommend_reason)
    end

    def test_the_recommendation_changes_and_the_old_one_is_kept
        out = move

        assert_equal ["b, second", "a, first", "the rxinfo is gone"], moved
        assert_includes out, "— recommend: b, second — recommendation " \
                             "changed from a: the rxinfo is gone"
    end

    def test_the_change_is_one_event_and_undo_restores_it
        before = db[:events].count
        move

        assert_equal before + 1, db[:events].count
        ok("undo", BETA)
        assert_equal ["a, first", nil, nil], moved
    end

    def test_a_second_change_keeps_the_one_it_replaced
        move
        move("a, back again", reason: "the first was right")

        assert_equal ["a, back again", "b, second"], moved.first(2)
    end

    def test_json_carries_the_pick_it_replaced_and_why
        move
        item = JSON.parse(ok("show", BETA, "O1", "--json"))["item"]

        assert_equal "b, second", item["recommend"]
        assert_equal({ "from" => "a", "reason" => "the rxinfo is gone" },
                     item["recommend_change"])
    end

    def test_a_question_never_changed_has_no_change
        item = JSON.parse(ok("show", BETA, "O1", "--json"))["item"]

        assert_nil item["recommend_change"]
        refute_includes markdown, "recommendation changed"
    end

    def test_a_label_not_among_the_choices_is_refused
        assert_refused("ask", BETA, "O1", "--recommend", "z, why", "--reason",
                       "r", "O1: recommend: 'z,' is not an option; `LABEL, " \
                            "why` with a label of choices (G5)")
    end

    def test_a_recommendation_with_no_why_is_refused
        assert_refused("ask", BETA, "O1", "--recommend", "b", "--reason", "r",
                       "gives no why")
    end

    def test_a_missing_reason_is_refused
        assert_refused("ask", BETA, "O1", "--recommend", "b, second",
                       "O1: a changed recommendation needs --reason")
        assert_refused("ask", BETA, "O1", "--recommend", "b, second",
                       "--reason", " ", "needs --reason")
    end

    def test_a_reason_alone_is_refused
        assert_refused("ask", BETA, "O1", "--reason", "r",
                       "O1: --recommend gives the new recommendation")
    end

    def test_the_same_recommendation_is_refused
        assert_refused("ask", BETA, "O1", "--recommend", "a, first",
                       "--reason", "r", "O1 already recommends that")
    end

    def test_an_answered_question_is_refused
        ok("answer", BETA, "O1", "--decision", "a: first", "--date",
           "2026-11-21")

        assert_refused("ask", BETA, "O1", "--recommend", "b, second",
                       "--reason", "r", "O1 is not asked under Open")
    end

    def test_a_question_without_choices_is_refused
        ok("ask", BETA, "Another?", "--title", "Other", *CASE, "--no-picture",
           "w2")

        assert_refused("ask", BETA, "O2", "--recommend", "a, x", "--reason",
                       "r", "O2 has no choices to recommend among")
    end

    def test_by_and_other_flags_are_refused_with_it
        assert_refused("ask", BETA, "O1", "--recommend", "b, second",
                       "--reason", "r", "--by", "none", "two calls")
        assert_refused("ask", BETA, "O1", "--recommend", "b, second",
                       "--reason", "r", "--title", "T",
                       "takes only --recommend and --reason, not --title")
    end
end
