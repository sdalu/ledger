# frozen_string_literal: true

require "fileutils"

require "ledger/hooks/edit_record"
require "ledger/hooks/ledger_commands"
require "ledger/hooks/ledgers"

module Ledger
    module Hooks
        # PreToolUse on Bash, in the main session only (a payload with an
        # agent_id is a delegate's): a bin/ledger command that writes is
        # refused while a live ledger is in the session's place and the
        # session has not invoked the orchestration skill with the Skill
        # tool, or by its slash command. The invocation is looked for in
        # the session's transcript (a line naming the Skill tool with
        # the skill `orchestration`, a plugin-qualified name ending in
        # `:orchestration` too, or a `<command-name>` entry), stopping at
        # the first hit; a hit is kept in `skill_calls/SESSION_ID`
        # beside the journal file, so later calls skip the scan.
        #
        # The read-only words, no live ledger, a delegate, a missing or
        # unreadable transcript, and any other command pass.
        module SkillGate
            READ_ONLY = %w[show status stats survey brief help inbox].freeze
            SKILL = /"name"\s*:\s*"Skill"/
            NAMED = /"skill"\s*:\s*"(?:[^"]*:)?orchestration"/
            SLASH = %r{<command-name>/?(?:[^<]*:)?orchestration</command-name>}
            REASON = "Refused: the orchestration skill must be invoked " \
                     "with the Skill tool before a ledger write; invoke " \
                     "it, then retry the command."

            module_function

            def call(payload)
                return Answer.pass unless payload["tool_name"] == "Bash" &&
                                          payload["agent_id"].to_s.empty?

                return Answer.pass if writers(command(payload)).empty? ||
                                      live(payload).empty? || invoked?(payload)

                Answer.json(deny)
            end

            def command(payload)
                input = payload["tool_input"]
                input.is_a?(Hash) ? input["command"].to_s : ""
            end

            def live(payload) = Ledgers.read(payload, derive: false)

            # The ledger commands of COMMAND that write.
            def writers(command)
                return [] unless command.include?("ledger")

                LedgerCommands.in(command).reject { read_only?(it) }
            end

            def read_only?(call)
                case call.action
                when nil then true
                when "check" then call.args.include?("--peek")
                else READ_ONLY.include?(call.action)
                end
            end

            # Whether the session invoked the skill: remembered, else
            # looked for in the transcript and remembered.
            def invoked?(payload)
                id = payload["session_id"].to_s
                return true if kept?(id)

                found = scan(payload["transcript_path"].to_s)
                keep(id) if found
                found
            end

            # A transcript that cannot be read passes.
            def scan(path)
                return true unless File.file?(path)

                File.foreach(path).any? { named?(it) }
            rescue SystemCallError, IOError
                true
            end

            def named?(line)
                line.include?("orchestration") &&
                    ((SKILL.match?(line) && NAMED.match?(line)) ||
                     SLASH.match?(line))
            end

            def kept?(id) = EditRecord::BARE.match?(id) && File.file?(file(id))

            def keep(id)
                return unless EditRecord::BARE.match?(id)

                FileUtils.mkdir_p(File.dirname(file(id)))
                File.write(file(id), "")
            end

            def file(id)
                File.join(File.dirname(EditRecord.record(id), 2),
                          "skill_calls", id)
            end

            def deny
                { hookSpecificOutput: { hookEventName: "PreToolUse",
                                        permissionDecision: "deny",
                                        permissionDecisionReason: REASON } }
            end
        end
    end
end
