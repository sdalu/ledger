# frozen_string_literal: true

require_relative "user_ask_case"

# `user-ask`: a title that reads the same as an earlier ask's is refused
# with a pointer to it, unless `--new`, which remembers what it repeats.
class UserAskRepeatTest < UserAskCase
    def test_a_title_that_reads_the_same_points_to_the_earlier_ask
        file("What about the viewer?")
        ok("user-ask", BETA, "U1", "--answer", "It is fine.")

        assert_refused("user-ask", BETA, "what ABOUT the viewer", "--quote",
                       "q", "U1 What about the viewer? — answered asks the " \
                            "same: read its answer there")
        assert_equal 1, asks.length
    end

    def test_a_different_title_is_no_repeat
        file("What about the viewer?")
        file("What about the waker?")

        assert_equal 2, asks.length
    end

    def test_new_files_the_repeat_and_remembers_what_it_repeats
        file("What about the viewer?")
        file("what about the viewer", "--new")

        assert_equal 2, asks.length
        assert_equal [nil, asks.first[:id]], column(:repeat_of)
    end

    def test_the_repeat_check_reads_the_ledger_not_the_dry_run
        file("one thing")
        out = ok("user-ask", BETA, "another thing", "--quote", "q",
                 "--dry-run")

        assert_includes out, "dry run: nothing written"
        assert_equal 1, asks.length
    end

    def test_the_repeat_refusal_records_a_matched_repeat
        file("same words")
        cli("user-ask", BETA, "same words", "--quote", "q")

        assert_includes threads_rows, ["asks.matched-repeat", nil, "U1"]
    end

    def test_the_refusal_is_the_rule_ask_repeat
        file("same words")
        cli("user-ask", BETA, "same words", "--quote", "q")

        assert_includes db[:outcomes].where(kind: "refusal").select_map(:rule),
                        "ask-repeat"
    end
end
