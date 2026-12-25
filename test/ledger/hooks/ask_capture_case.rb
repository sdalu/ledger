# frozen_string_literal: true

require "json"
require "time"

require_relative "helper"
require "ledger/threads_events"

# What the ask-capture tests share: a transcript of the user's messages,
# the hook run on it, asks filed and marks recorded.
class AskCaptureCase < HookTest
    SESSION = "s-ask-1"
    SAID = "2020-01-01T10:00:00.000Z"
    QUESTION = "Where does the journal live on this host?"

    def record(text, stamp)
        JSON.generate(type: "user", timestamp: stamp,
                      origin: { kind: "human" },
                      message: { role: "user", content: text })
    end

    def transcript(*texts, at: SAID)
        path = File.join(@dir, "transcript.jsonl")
        File.write(path, texts.map { |text| "#{record(text, at)}\n" }.join)
        path
    end

    def stop(*texts, at: SAID, **extra)
        texts = [QUESTION] if texts.empty?
        path = transcript(*texts, at:)
        hook("ask-capture", session_id: SESSION, transcript_path: path,
                            **extra)
    end

    def file_ask(quote)
        write("user-ask") do |change|
            change.insert(:asks, n: change.next_id("U"), title: "An ask",
                                 quote:, asked_at: change.at)
        end
    end

    def mark(quote)
        Ledger::ThreadsEvents.record(
            mechanism: "asks", event: "marked-not-ask", detail: quote,
            path: @journal.path, ledger_id: @ledger[:id], session: SESSION,
            err: nil
        )
    end

    def rules = db[:outcomes].order(:id).select_map(:rule)
end
