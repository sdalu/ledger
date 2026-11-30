# frozen_string_literal: true

require "ledger/outcomes"

module Ledger
    module Hooks
        # PostToolUse on Bash: when the command ran `ledger … check` or
        # `ledger … status`, the last `Status (TITLE) —` line it printed
        # goes to the user as a systemMessage, its title naming the
        # ledger. The user does not see tool output, so a check that ran
        # is no heartbeat until this shows it. Nothing is denied or
        # rewritten; the standard library alone, since it runs after
        # every Bash call. A line shown records a `practice` outcome
        # `status-label` (Outcomes), the title its detail, written only
        # when a live ledger sits at the payload's places and the title
        # differs from the last one recorded for the session and ledger.
        module Heartbeat
            # `ledger` as a command word (bin/ledger, ./ledger), not
            # ledger-viewer, then check or status later on
            # the line.
            LEDGER = %r{(?:^|[\s/])ledger\s.*\b(?:check|status)\b}
            STATUS = /^Status \(.+\) — .+$/
            TITLE = /\AStatus \((.+?)\) — /
            KEYS = %w[stdout output content].freeze

            module_function

            def call(payload)
                return Answer.pass unless payload["tool_name"] == "Bash"
                return Answer.pass unless LEDGER.match?(command(payload))

                line = output(payload["tool_response"]).scan(STATUS).last
                return Answer.pass unless line

                label(payload, line)
                Answer.json(systemMessage: line)
            end

            # The title LINE shows, as an outcome.
            # A line without the Status (TITLE) form names no ledger, and
            # a hook must never raise over the row it would write.
            def label(payload, line)
                title = TITLE.match(line)&.[](1) or return

                Outcomes.record(kind: "practice", rule: "status-label",
                                places: Places.of(payload), live: true,
                                session: Outcomes.session(payload),
                                changed: true, err: nil, detail: title)
            end

            def command(payload)
                input = payload["tool_input"]
                input.is_a?(Hash) ? input["command"].to_s : ""
            end

            # The tool's printed output, whatever shape the response takes.
            def output(response)
                case response
                when String then response
                when Hash then KEYS.map { response[it].to_s }.join("\n")
                when Array then response.map { output(it) }.join("\n")
                else ""
                end
            end
        end
    end
end
