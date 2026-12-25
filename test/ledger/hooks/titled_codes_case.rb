# frozen_string_literal: true

require "json"

require_relative "helper"

# titled-codes tests: a transcript with a last reply, the hook run on
# it, the `replies.code-untitled` rows read back.
class TitledCodesCase < HookTest
    SESSION = "s-titled-1"
    OTHER = "#{PLACE}/LEDGER-two.md".freeze

    # A transcript of the user's message, the EXTRA records, then a
    # reply of TEXT.
    def reply_file(text, extra: [])
        path = File.join(@dir, "transcript.jsonl")
        reply = { type: "assistant",
                  message: { content: [{ type: "text", text: }] } }
        records = [{ type: "user", message: { content: "go" } }, *extra, reply]
        File.write(path, records.map { "#{JSON.generate(it)}\n" }.join)
        path
    end

    def stop(text, extra: [], **)
        hook("titled-codes", session_id: SESSION,
                             transcript_path: reply_file(text, extra:), **)
    end

    def titled(**columns)
        write("import") { piece(it, title: "Bench pairs ready", **columns) }
    end

    def rows(rule) = db[:outcomes].where(rule:).all
end
