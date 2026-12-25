# frozen_string_literal: true

require "ledger/carried"
require "ledger/carried/lines"
require "ledger/transcript"

module Ledger
    module Carried
        # The carried word itself: the record with the message's id (its
        # `uuid`) in the carrier's transcript, which is the file named by
        # the carrier's session id in the project directory its session
        # row names; the same id in another project directory is an
        # ambiguity, refused. Only a prompt the user typed counts, judged
        # by the fields the harness sets, never by what the text says.
        module Source
            Found = Data.define(:path, :at, :text)
            KINDS = %w[user attachment].freeze

            module_function

            # The Found of MESSAGE in the transcript of the session row
            # SESSION ({session_id:, cwd:}); Refusal when it is not one
            # typed prompt, once.
            def find(env, session, message)
                path = locate(Transcript.projects(env), session)
                record = one(Lines.read(path, message), message, path)
                reason = untyped(record)
                Carried.refuse(:typed, "#{message} is #{reason}") if reason
                at = Lines.time(record)
                Carried.refuse(:source, "#{message} has no time") unless at
                Found.new(path:, at:, text: Lines.text(record))
            end

            def locate(projects, session)
                name = "#{session[:session_id]}.jsonl"
                own = File.join(projects, dir(session[:cwd]), name)
                others = Dir.glob(File.join(projects, "*", name)) - [own]
                if others.any?
                    Carried.refuse(:carrier, "#{name} is in more than one " \
                                             "project directory")
                end
                return own if File.file?(own)

                Carried.refuse(:carrier, "no #{name} in the project " \
                                         "directory of #{session[:cwd]}")
            end

            def dir(cwd) = cwd.to_s.gsub(/[^A-Za-z0-9]/, "-")

            # The one record of RECORDS with the id MESSAGE.
            def one(records, message, path)
                hits = records.select { it["uuid"] == message }
                return hits.first if hits.one?

                found = hits.empty? ? "no record" : "#{hits.size} records"
                Carried.refuse(:source, "#{found} #{message} in #{path}")
            end

            # Why RECORD is no prompt the user typed, nil when it is: a
            # type user record, or a queued_command attachment, of origin
            # kind human on the main thread, no tool result.
            def untyped(record)
                kind = record["type"]
                return "a #{kind} record" unless KINDS.include?(kind)
                return "an attachment that is no typed prompt" if
                    kind == "attachment" && !queued?(record)

                marks(record) || origin(record["origin"] ||
                                        record.dig("attachment", "origin"))
            end

            def queued?(record)
                attachment = record["attachment"]
                attachment.is_a?(Hash) &&
                    attachment["type"] == "queued_command" &&
                    attachment["humanTurn"] != false
            end

            def marks(record)
                return "a subagent thread" if record["isSidechain"]
                return "a hook or reminder injection" if record["isMeta"]
                return "a compaction summary" if record["isCompactSummary"]

                "a tool result" if tool_result?(record)
            end

            def tool_result?(record)
                blocks = record.dig("message", "content")
                blocks.is_a?(Array) && blocks.any?(&method(:result?))
            end

            def result?(block)
                block.is_a?(Hash) && block["type"] == "tool_result"
            end

            def origin(origin)
                kind = origin.is_a?(Hash) ? origin["kind"] : nil
                return if kind == "human"
                return "a peer message delivered on a socket" if kind == "peer"

                "of origin #{kind.inspect}, not human"
            end
        end
    end
end
