# frozen_string_literal: true

require "ledger/commands/heard"
require "ledger/outcomes"
require "ledger/threads_events"
require "ledger/viewer_state"

module Ledger
    module Commands
        # `viewer-status PATH`: asks the viewer's health URL now
        # (ViewerProbe) and prints `viewer up`, or `viewer down (REASON)`
        # with exit 1; a probe that finds it down is recorded as a
        # `replies.viewer-down` outcome of the ledger. `--detail-inline`
        # marks the reply as carrying its detail in the text because the
        # viewer is down (`replies.detail-inline`); refused while the
        # viewer is up. `--up --quote WORDS` files the user's word "the
        # viewer is up", for this session only (ViewerState), the quote
        # looked for in the user's messages as other quotes are (Heard).
        # No ledger item, event or beat is written.
        class ViewerStatus < CLI::Command
            include Heard

            USAGE = "PATH"
            SYNOPSIS = "PATH [--detail-inline | --up --quote WORDS]"
            SUMMARY = "ask whether the viewer answers its health URL; " \
                      "record the detail carried inline when it is down, " \
                      "or the user's word that it is up; writes no ledger"
            OPTIONS = {
                quote: ["--quote WORDS",
                        "with --up: the user's words, verbatim"],
                said_in: Heard::SAID_IN
            }.freeze

            private

            def flags(parser)
                parser.on("--up", "the user said the viewer is up: it " \
                                  "counts as up for this session") do
                    @opts[:up] = true
                end
                parser.on("--detail-inline", "this reply carries the detail " \
                                             "inline, the viewer being " \
                                             "down") do
                    @opts[:detail_inline] = true
                end
            end

            def run(path)
                refuse("--up and --detail-inline do not go together") if
                    @opts[:up] && @opts[:detail_inline]
                @ledger = journal.ledger(path)[:id]
                return said_up if @opts[:up]

                result, = ViewerState.read(journal.path, fresh: true)
                return unknown unless result

                record(result)
                report(result)
            end

            def said_up
                quote = line(need(:quote), "--quote")
                session = Outcomes.session
                refuse("no session id (CLAUDE_CODE_SESSION_ID unset)") unless
                    ViewerState::BARE.match?(session.to_s)
                quoted!(quote)
                ViewerState.say_up(session, journal.path)
                @out.puts "viewer up: the user's word, for this session"
                0
            end

            def unknown
                refuse("the probe is off (LEDGER_VIEWER_URL=off)") if
                    @opts[:detail_inline]
                @out.puts "viewer unknown (the probe is off)"
                0
            end

            # The rows of this probe: viewer-down when it found the viewer
            # down, detail-inline when asked.
            def record(result)
                session = Outcomes.session
                if result.up
                    refuse("the viewer is up: the detail stays on the page") if
                        @opts[:detail_inline]
                    return
                end
                event("viewer-down", result.reason, session)
                return unless @opts[:detail_inline]

                refuse_said(session)
                event("detail-inline", result.reason, session)
            end

            def refuse_said(session)
                return unless ViewerState.up_said?(session, journal.path)

                refuse("the user said the viewer is up: the detail stays " \
                       "on the page")
            end

            def event(name, detail, session)
                ThreadsEvents.record(mechanism: "replies", event: name, detail:,
                                     ledger_id: @ledger, session:,
                                     path: journal.path, err: @err)
            end

            def report(result)
                return say("viewer up", 0) if result.up

                if ViewerState.up_said?(Outcomes.session, journal.path)
                    return say("viewer up (the user's word; the probe says " \
                               "down: #{result.reason})", 0)
                end
                say("viewer down (#{result.reason})", 1)
            end

            def say(text, status)
                @out.puts text
                status
            end
        end
    end
end
