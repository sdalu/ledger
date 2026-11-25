# frozen_string_literal: true

require "json"

require "ledger/delegates"
require "ledger/hooks/dispatch_writers"

module Ledger
    module Hooks
        # PreToolUse and PostToolUse on every tool: what a delegate does
        # is seen here, not written by the delegate (docs/journal.md,
        # section 7). A call carrying an `agent_id` is a delegate's. On
        # an agent's first call its transcript (the payload's
        # `agent_transcript_path`, else `subagents/agent-ID.jsonl` beside
        # the session's transcript) is read for the head of its brief:
        # the `Piece: ADDRESS P<n>` header binds the agent to that piece
        # exactly, and the commands of the `Gates:` header are kept with
        # the binding. Every call of a bound agent is recorded against
        # its piece (Delegates). An agent whose brief has no such header
        # records nothing. A call of the session itself (no `agent_id`)
        # is none of this. Nothing is denied or answered, the ledger's
        # journal is never opened; the standard library alone.
        module DelegateSeen
            PIECE = %r{\APiece:[[:space:]]*(/\S+\.md)[[:space:]]+
                       (P[1-9][0-9]*)[[:space:]]*\z}x
            GATES = /\AGates:[[:space:]]*(.*)\z/
            # What follows a gate command in a brief: the outcome wanted.
            WANTED = /[[:space:]]+(?:(?:must|should)[[:space:]]+be[[:space:]]+)?
                     (?:green|passes|passed|clean)\b.*\z/x
            REMARK = /[[:space:]]*\([^)]*\)/
            SPLIT = /;|\bthen\b/
            AGENT = /\A[A-Za-z0-9]+\z/
            # How much of a transcript is read to find its brief.
            HEAD = 65_536

            module_function

            def call(payload, now: Time.now)
                session = payload["session_id"].to_s
                agent = payload["agent_id"].to_s
                return Answer.pass unless Delegates::BARE.match?(session) &&
                                          AGENT.match?(agent)

                at = (now.to_f * 1000).to_i
                called(payload, session, agent, at) if
                    bound?(payload, session, agent, at)
                Answer.pass
            end

            def called(payload, session, agent, at)
                pre = payload["hook_event_name"] == "PreToolUse"
                Delegates.append(session, "C", at, agent, pre ? "pre" : "post",
                                 payload["tool_name"].to_s,
                                 gate(session, agent, payload))
            end

            # Whether AGENT is bound to a piece, binding it on its first
            # call from its brief.
            def bound?(payload, session, agent, at)
                lines = Delegates.lines(session)
                return true if lines.any? { it[0] == "B" && it[2] == agent }

                address, ref, gates = brief(payload, agent)
                return false unless address

                Delegates.append(session, "B", at, agent, address, ref,
                                 JSON.generate(gates))
                true
            end

            # [address, ref, gates] the head of the agent's brief names,
            # nil when it names no piece.
            def brief(payload, agent)
                block = DispatchWriters.block(head(path(payload, agent)))
                piece = block.filter_map { PIECE.match(it)&.captures }.first
                [*piece, gates(block)] if piece
            end

            def path(payload, agent)
                given = payload["agent_transcript_path"].to_s
                return given unless given.empty?

                main = payload["transcript_path"].to_s
                return "" if main.empty?

                "#{main.delete_suffix(".jsonl")}/subagents/agent-#{agent}.jsonl"
            end

            # The brief at the head of the transcript: the text of its
            # first message, read within HEAD bytes; "" when unreadable.
            def head(path)
                return "" unless File.file?(path)

                bytes = File.open(path, "rb") { it.read(HEAD) }.to_s
                line = bytes.force_encoding(Encoding::UTF_8).lines.first.to_s
                text(JSON.parse(line)) || line.gsub("\\n", "\n")
            rescue SystemCallError, JSON::ParserError
                line.to_s.gsub("\\n", "\n")
            end

            # The text of a transcript line's message.
            def text(entry)
                content = entry.is_a?(Hash) && entry.dig("message", "content")
                return content if content.is_a?(String)
                return unless content.is_a?(Array)

                content.filter_map { it["text"] if it.is_a?(Hash) }.join("\n")
            end

            # The command of the agent's brief that its Bash call runs,
            # "" when it runs none.
            def gate(session, agent, payload)
                return "" unless payload["tool_name"] == "Bash"

                input = payload["tool_input"]
                command = (input.is_a?(Hash) ? input["command"] : "").to_s
                command = command.gsub(/\s+/, " ")
                named(session, agent).find { command.include?(it) }.to_s
            end

            def named(session, agent)
                bound = Delegates.lines(session)
                                 .find { it[0] == "B" && it[2] == agent }
                JSON.parse(bound&.last || "[]")
            end

            # The commands a brief names under `Gates:`: those in backticks,
            # else its clauses (split at `;` and `then`, a remark in
            # parentheses dropped first) less the outcome wanted
            # ("... rake must be green").
            def gates(block)
                value = block.filter_map { GATES.match(it)&.captures&.first }
                             .first.to_s
                ticked = value.scan(/`([^`]+)`/).flatten
                found = ticked.empty? ? clauses(value) : ticked
                found.map { it.gsub(/\s+/, " ").strip }.reject(&:empty?)
            end

            def clauses(value)
                value.gsub(REMARK, "").split(SPLIT)
                     .map { it.sub(WANTED, "") }
            end
        end
    end
end
