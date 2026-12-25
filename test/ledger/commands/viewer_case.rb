# frozen_string_literal: true

require "json"

require_relative "helper"
require_relative "../../support/viewer_stub"

# A command case with a viewer stub to name: the session id and the
# probe's URL are the test's, and restored after it.
class ViewerCase < CommandCase
    SESSION = "0000-viewer-test"
    OTHER = "0000-viewer-other"

    def setup
        @kept = ENV.values_at("CLAUDE_CODE_SESSION_ID", "LEDGER_VIEWER_URL")
        ENV["CLAUDE_CODE_SESSION_ID"] = SESSION
        super
    end

    def teardown
        super
        ENV["CLAUDE_CODE_SESSION_ID"], ENV["LEDGER_VIEWER_URL"] = @kept
    end

    # The block run with the probe aimed at a stub in MODE.
    def viewer(mode)
        ViewerStub.run(mode) do |stub|
            ENV["LEDGER_VIEWER_URL"] = stub.url
            yield stub
        end
    end

    def rows(event, *columns)
        db[:outcomes].where(rule: "replies.#{event}").order(:id).all
                     .map { |row| row.values_at(*columns) }
    end

    # The user's transcript, holding MESSAGES, for session SESSION.
    def said(*messages)
        path = File.join(ENV.fetch("CLAUDE_CONFIG_DIR"), "projects", "p",
                         "#{SESSION}.jsonl")
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, messages.map { said_record(it) }.join("\n"))
    end

    def said_record(text)
        JSON.generate(type: "user", timestamp: Time.now.utc.iso8601(3),
                      origin: { kind: "human" },
                      message: { role: "user", content: text })
    end

    def stored(session = SESSION)
        File.join(File.dirname(ENV.fetch("LEDGER_JOURNAL")), "viewer", "up",
                  session)
    end
end
