# frozen_string_literal: true

require "json"

module Ledger
    # The session's last reply, read from its transcript (the JSONL file
    # Claude Code keeps, see Transcript): the text blocks of the
    # assistant records of the main thread that follow its last record
    # of the user's (a tool result included), tool calls and thinking
    # left out. Read only.
    #
    #     Ledger::LastReply.read(path)   # => "P5 (bench pairs) is out."
    module LastReply
        # A record that is no part of the main thread's talk.
        ASIDE = %w[isMeta isSidechain isCompactSummary].freeze

        module_function

        # The text of the last reply of the transcript at PATH, its blocks
        # joined by a line break; "" when there are none.
        def read(path)
            reply = []
            File.foreach(path) do |line|
                record = parse(line)
                next unless record && ASIDE.none? { record[it] }

                reply.clear if record["type"] == "user"
                reply.concat(blocks(record)) if record["type"] == "assistant"
            end
            reply.join("\n")
        end

        def parse(line)
            record = JSON.parse(line)
            record if record.is_a?(Hash)
        rescue JSON::ParserError
            nil
        end

        # The text blocks of an assistant RECORD.
        def blocks(record)
            content = record.dig("message", "content")
            return [content] if content.is_a?(String)
            return [] unless content.is_a?(Array)

            content.filter_map do |block|
                block["text"] if block.is_a?(Hash) && block["type"] == "text"
            end
        end
    end
end
