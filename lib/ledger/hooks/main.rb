# frozen_string_literal: true

require "json"

module Ledger
    # The hooks (docs/journal.md, section 7): `bin/ledger hook NAME` reads
    # the hook payload on stdin and answers on stdout and by exit
    # status as the harness expects. This file is the dispatcher and
    # needs the standard library alone, so the hooks that need no bundle
    # (heartbeat, journal-write, stamp) start without bundler; each
    # hook's file is required when it runs.
    #
    #     exit Ledger::Hooks.main(["heartbeat"])
    module Hooks
        # Hook word => the constant its file defines.
        NAMES = { "heartbeat" => :Heartbeat,
                  "brief-constraints" => :BriefConstraints,
                  "brief-piece" => :BriefPiece,
                  "delegate-seen" => :DelegateSeen,
                  "journal-write" => :JournalWrite,
                  "finish" => :Finish,
                  "inbox" => :Inbox,
                  "edit-record" => :EditRecord,
                  "commit-record" => :CommitRecord,
                  "word-gate" => :WordGate,
                  "skill-gate" => :SkillGate,
                  "uncommitted" => :Uncommitted,
                  "session-start" => :SessionStart,
                  "status-stop" => :StatusStop,
                  "ask-capture" => :AskCapture,
                  "one-list" => :OneList,
                  "viewer-guard" => :ViewerGuard,
                  "titled-codes" => :TitledCodes,
                  "stamp" => :Stamp }.freeze

        # The hooks that decide from the Bash command's text alone whether
        # the call could concern them, hook word => a pattern the command
        # must show: a command that does not pass at once, before the
        # library or the bundle is loaded (word-gate reads git calls,
        # skill-gate ledger launchers, each by the same text the hook
        # itself looks for first). Every other command is decided by
        # the hook, so the test errs only toward loading.
        CONCERN = { "word-gate" => /\bgit\b/,
                    "skill-gate" => /ledger/ }.freeze

        # What a hook answers: the text for stdout, the text for stderr,
        # the exit status (2 refuses, on the events that take a refusal).
        Answer = Data.define(:out, :err, :status) do
            def self.pass = new(out: nil, err: nil, status: 0)

            def self.json(doc)
                new(out: JSON.generate(doc), err: nil, status: 0)
            end

            def self.refuse(text) = new(out: nil, err: text, status: 2)

            # A PreToolUse refusal: the tool call is not made, REASON
            # shown to the session.
            def self.deny(reason)
                json(hookSpecificOutput: {
                         hookEventName: "PreToolUse",
                         permissionDecision: "deny",
                         permissionDecisionReason: reason
                     })
            end
        end

        module_function

        # -> the exit status. An unknown hook word is the launcher's
        # misuse: exit 1, which no event reads as a refusal.
        def main(argv, input: $stdin, out: $stdout, err: $stderr)
            name = argv.first
            unless NAMES.key?(name)
                err.puts "ledger hook: no hook #{name.inspect}; " \
                         "one of #{NAMES.keys.join(", ")}"
                return 1
            end
            answer = answer(name, input.binmode.read)
            out.puts answer.out if answer.out
            err.puts answer.err if answer.err
            answer.status
        end

        # Any error of the hook's own is a silent pass: a hook never
        # blocks a session, a dispatch or a command on its own failure.
        def answer(name, text)
            payload = JSON.parse(text.force_encoding(Encoding::UTF_8))
            return Answer.pass unless payload.is_a?(Hash)

            return Answer.pass unless concerned?(name, payload)

            require "ledger/hooks/#{name.tr("-", "_")}"
            answer = const_get(NAMES.fetch(name)).call(payload)
            denied(name, payload, answer)
            answer
        rescue StandardError, ScriptError
            Answer.pass
        end

        # Whether the hook has to look at the call: always, but for the
        # hooks of CONCERN whose pattern the command does not show. The
        # bundle those need is set up here, only when they do look, since
        # they start without it (bin/ledger).
        def concerned?(name, payload)
            pattern = CONCERN[name]
            return true unless pattern

            input = payload["tool_input"]
            command = input.is_a?(Hash) ? input["command"].to_s : ""
            return false unless pattern.match?(command)

            require "bundler/setup"
            true
        end

        # A PreToolUse deny recorded as a refusal under the hook's name,
        # its reason the detail; the recorder never raises nor prints
        # here, so the answer stays the hook's.
        def denied(name, payload, answer)
            reason = deny_reason(answer) or return

            require "ledger/outcomes"
            Outcomes.record(kind: "refusal", rule: name, detail: reason,
                            places: Places.of(payload),
                            session: Outcomes.session(payload), err: nil)
        rescue StandardError, ScriptError
            nil
        end

        # The reason of an answer that denies; nil for any other.
        def deny_reason(answer)
            output = answer.out && JSON.parse(answer.out)["hookSpecificOutput"]
            return unless output.is_a?(Hash) &&
                          output["permissionDecision"] == "deny"

            output["permissionDecisionReason"].to_s
        end
    end
end
