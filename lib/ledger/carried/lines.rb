# frozen_string_literal: true

require "json"
require "time"

require "ledger/carried"
require "ledger/transcript"

module Ledger
    module Carried
        # The records of a transcript, read whole. A line that does not
        # parse is skipped, unless it holds NEEDLE: a record that may be
        # the one looked for and cannot be read is no reason to go on.
        module Lines
            module_function

            def read(path, needle = nil)
                File.foreach(path).filter_map { record(it, needle) }
            rescue SystemCallError, EncodingError => e
                raise Refusal.new(:unreadable,
                                  "#{path} cannot be read (#{e.class})")
            end

            def record(line, needle)
                found = JSON.parse(line)
                found if found.is_a?(Hash)
            rescue JSON::ParserError
                return unless needle && line.include?(needle)

                raise Refusal.new(:unreadable,
                                  "a line holding #{needle} is not JSON")
            end

            # The text of RECORD's message, system reminders left out.
            def text(record)
                content = record.dig("message", "content")
                content = record.dig("attachment", "prompt") if
                    record["type"] == "attachment"
                parts = content.is_a?(Array) ? texts(content) : [content]
                parts.join("\n").gsub(Transcript::REMINDER, " ")
            end

            def texts(content)
                content.filter_map { it["text"] if it.is_a?(Hash) }
            end

            # RECORD's time in epoch milliseconds, nil when it has none.
            def time(record)
                (Time.iso8601(record["timestamp"].to_s).to_r * 1000).to_i
            rescue ArgumentError
                nil
            end
        end
    end
end
