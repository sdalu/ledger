# frozen_string_literal: true

require_relative "titled_codes_case"

# titled-codes: a code of an item of the session's live ledgers in the
# last reply, without its title in its sentence or in brackets right
# after it, sends the stop back and is recorded.
class TitledCodesTest < TitledCodesCase
    def test_a_bare_code_holds_the_stop_and_is_recorded
        titled
        answer = stop("P1 is out.")

        assert_equal 2, answer.status
        assert_match(/P1 \(Bench pairs ready\)/, answer.err)
        row = rows("replies.code-untitled").first
        assert_equal ["P1", "Bench pairs ready", SESSION],
                     row.values_at(:ref, :detail, :session)
        assert_equal @ledger[:id], row[:ledger_id]
    end

    def test_the_title_in_the_sentence_passes
        titled

        assert_equal Ledger::Hooks::Answer.pass,
                     stop("The bench pairs ready piece, P1, is out.")
        assert_empty rows("replies.code-untitled")
    end

    def test_the_title_in_brackets_right_after_passes
        titled

        assert_equal Ledger::Hooks::Answer.pass,
                     stop("P1 (Bench pairs ready) is out; then P1 [bench " \
                          "pairs ready. soon] too")
    end

    def test_the_first_three_words_or_four_in_a_row_pass
        write("import") { piece(it, title: "Cut the long tail of the pairs") }

        assert_equal 0, stop("P1 (cut the long) is out").status
        assert_equal 0, stop("P1: the long tail of it").status
        assert_equal 2, stop("P1: the long tail").status
    end

    def test_a_title_in_another_sentence_does_not_pass
        titled

        assert_equal 2, stop("Bench pairs ready. P1 is out.").status
    end

    def test_a_code_in_backticks_or_a_fence_passes
        titled

        assert_equal 0, stop("see `P1` here").status
        assert_equal 0, stop("a block:\n```\nP1 is out\n```\ndone").status
    end

    def test_a_number_of_no_item_passes
        titled

        assert_equal Ledger::Hooks::Answer.pass, stop("P9 and N1 and W1")
        assert_empty rows("replies.code-untitled")
    end

    def test_the_retry_passes
        titled

        assert_equal Ledger::Hooks::Answer.pass,
                     stop("P1 is out", stop_hook_active: true)
        assert_empty rows("replies.code-untitled")
    end

    def test_no_ledger_passes
        titled

        assert_equal Ledger::Hooks::Answer.pass,
                     stop("P1 is out", cwd: "/work/none")
    end
end
