# frozen_string_literal: true

require_relative "titled_codes_case"

# titled-codes: which text is read (the last reply, after the tool
# calls), and how two ledgers' codes are resolved.
class TitledCodesReplyTest < TitledCodesCase
    TOOLS = [{ type: "assistant",
               message: { content: [
                   { type: "text", text: "P1 first" },
                   { type: "tool_use", name: "Bash", input: { command: "P1" } }
               ] } },
             { type: "user",
               message: { content: [{ type: "tool_result",
                                      content: "P1" }] } }].freeze

    def test_only_the_last_reply_after_the_tool_calls_is_read
        titled

        assert_equal Ledger::Hooks::Answer.pass,
                     stop("all done", extra: TOOLS)
    end

    def test_an_unreadable_transcript_passes
        titled

        answer = hook("titled-codes", session_id: SESSION,
                                      transcript_path: "/nowhere.jsonl")
        assert_equal Ledger::Hooks::Answer.pass, answer
    end

    # P1 is titled in both ledgers; P2 only in the second: a code is
    # titled when the title of a ledger holding it is there.
    def test_two_ledgers_resolve_each_code_in_its_own
        titled
        other_ledger

        answer = stop("P1 (mail pairs sorted) ok; P2 is out; P3 is out")

        assert_equal 2, answer.status
        assert_match(/P2 \(Calendar range\)/, answer.err)
        refute_match(/P1 \(|P3/, answer.err)
        assert_equal(["P2"], rows("replies.code-untitled").map { it[:ref] })
    end

    def other_ledger
        @journal.create_ledger(OTHER, project: "alpha")
        Ledger::Write.run(@journal, OTHER, "piece", []) do |change|
            piece(change, title: "Mail pairs sorted")
            piece(change, title: "Calendar range")
        end
    end
end
