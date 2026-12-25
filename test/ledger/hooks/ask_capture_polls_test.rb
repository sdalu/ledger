# frozen_string_literal: true

require_relative "ask_capture_case"

# ask-capture: a sentence that is only a poll holds nothing, and is
# recorded once per message as `polls.typed`.
class AskCapturePollsTest < AskCaptureCase
    def test_a_bare_poll_passes_and_is_recorded_once
        2.times { assert_equal Ledger::Hooks::Answer.pass, stop("remains?") }

        assert_equal ["polls.typed"], rules.grep(/polls/)
    end

    def test_a_poll_beside_a_question_holds_on_the_question_only
        answer = stop("What remains?\nWhere does the journal live?")

        assert_equal 2, answer.status
        assert_includes answer.err, "  - Where does the journal live?"
        refute_includes answer.err, "What remains"
        assert_includes rules, "polls.typed"
    end
end
