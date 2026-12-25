# frozen_string_literal: true

require "time"

require_relative "ask_capture_case"

# ask-capture: the stop is held while the user's last message holds a
# question or an imperative that no filed ask quotes and no mark covers.
class AskCaptureTest < AskCaptureCase
    def test_an_unfiled_question_holds_the_stop
        answer = stop

        assert_equal 2, answer.status
        assert_includes answer.err, "  - #{QUESTION}"
        assert_includes answer.err, "user-ask #{ADDRESS} TITLE --quote"
        assert_includes answer.err, "user-ask #{ADDRESS} --not-an-ask"
        assert_includes rules, "asks.unfiled-held"
    end

    def test_an_unfiled_imperative_holds_the_stop
        answer = stop("Thanks. Add a column for the age to the viewer.")

        assert_equal 2, answer.status
        assert_includes answer.err, "  - Add a column for the age"
        refute_includes answer.err, "Thanks"
    end

    def test_a_filed_ask_quoting_the_message_passes
        file_ask("where does the journal live on this host")

        assert_equal Ledger::Hooks::Answer.pass, stop
    end

    def test_a_filed_ask_quoting_a_span_passes
        file_ask("the journal live on this host?")

        assert_equal Ledger::Hooks::Answer.pass, stop
    end

    def test_an_ask_filed_before_the_message_does_not_settle_it
        file_ask(QUESTION)
        later = (Time.now.utc + 3600).iso8601(3)

        assert_equal 2, stop(at: later).status
    end

    def test_a_marked_candidate_passes
        mark(QUESTION)

        assert_equal Ledger::Hooks::Answer.pass, stop
    end

    def test_a_mark_of_another_session_does_not_settle
        Ledger::ThreadsEvents.record(
            mechanism: "asks", event: "marked-not-ask", detail: QUESTION,
            path: @journal.path, ledger_id: @ledger[:id], session: "other",
            err: nil
        )

        assert_equal 2, stop.status
    end

    def test_a_filed_ask_settles_one_candidate_only
        file_ask("where does the journal live on this host")
        answer = stop("#{QUESTION}\nRemove the old migration notes now.")

        assert_equal 2, answer.status
        assert_includes answer.err, "Remove the old migration"
        refute_includes answer.err, "journal live"
    end

    def test_the_retry_passes
        assert_equal Ledger::Hooks::Answer.pass,
                     stop(stop_hook_active: true)
    end

    def test_no_ledger_passes
        assert_equal Ledger::Hooks::Answer.pass, stop(cwd: "/work/beta")
    end

    def test_a_message_with_no_candidate_passes
        assert_equal Ledger::Hooks::Answer.pass,
                     stop("Thanks, that reads well to me.")
    end

    def test_no_transcript_passes
        answer = hook("ask-capture", session_id: SESSION,
                                     transcript_path: File.join(@dir, "none"))

        assert_equal Ledger::Hooks::Answer.pass, answer
    end

    def test_only_the_last_message_is_read
        answer = stop(QUESTION, "Good, carry on.")

        assert_equal Ledger::Hooks::Answer.pass, answer
    end
end
