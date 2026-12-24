# frozen_string_literal: true

require "ledger/hooks/inbox"
require "ledger/hooks/resume_view"
require "ledger/hooks/sessions"

module Ledger
    module Hooks
        # SessionStart: whenever a live ledger is in the place, the
        # context opens with the line sending the session to the
        # orchestration skill, whatever the source (a cleared session
        # has lost the skill too). Entries the user wrote in the viewer
        # while no session ran are shown with the filing steps, whatever
        # the source; on startup, resume and compact the resume view follows,
        # its budget apart from the entries (the user's words are never
        # cut). Nothing to show: no output. Every source records the
        # session for the waker first (Sessions); a failure there costs
        # the record, never the context.
        module SessionStart
            SOURCES = %w[startup resume compact].freeze
            INTRO = "Entries are waiting in the ledger viewer's inbox, " \
                    "written before this session began."

            module_function

            SKILL_LINE = "Ask the user to type /orchestration before " \
                         "anything else, unless they already did in " \
                         "this session: ledger writes are refused " \
                         "until they do."

            def call(payload)
                remember(payload)
                text = context(payload, Ledgers.read(payload))
                return Answer.pass if text.empty?
                Answer.json(hookSpecificOutput: {
                                hookEventName: "SessionStart",
                                additionalContext: text.join("\n\n")
                            })
            end

            # The parts of the context: the skill line where a ledger is
            # live, the waiting entries, the resume view.
            def context(payload, found)
                view = ResumeView.render(found) if
                    SOURCES.include?(payload["source"])
                text = [entries(found), view].compact
                found.empty? ? text : [SKILL_LINE, *text]
            end

            def remember(payload)
                Sessions.record(payload)
            rescue StandardError
                nil
            end

            def entries(found)
                parts = Inbox.parts(found)
                return if parts.empty?
                steps = Inbox::STEPS.sub("before you stop",
                                         "before anything else")
                [INTRO, steps, *parts].join("\n")
            end
        end
    end
end
