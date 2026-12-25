# frozen_string_literal: true

require "ledger/hooks/ledgers"
require "ledger/last_reply"
require "ledger/outcomes"
require "ledger/text/titled"
require "ledger/threads_events"

module Ledger
    module Hooks
        # Stop: the session's last reply is read from its transcript (the
        # text blocks of the main thread, not the tool calls), and a code
        # of an item of the session's live ledgers (G P O U Z D X F and a
        # number, outside code spans and fenced blocks) that stands
        # without its title in its sentence or in brackets right after it
        # sends the stop back, listing each bare code with its title
        # (Text::Titled, rule K1 of the threads design). A code that names
        # no item of a live ledger is not read. Each code refused is
        # recorded as a `replies.code-untitled` event, so that the rule
        # can be tuned; `code-false-positive` records the refusal that was
        # wrong. On the retry (stop_hook_active) the stop goes through. It
        # writes no ledger.
        module TitledCodes
            module_function

            def call(payload)
                return through(payload, "retry") if payload["stop_hook_active"]

                found = Ledgers.read(payload, derive: false)
                return through(payload, "no ledger") if found.empty?

                bare = Text::Titled.bare(reply(payload), ledgers(found))
                return through(payload, "every code titled") if bare.empty?

                send_back(payload, bare)
            end

            # The last reply of the session; "" when its transcript cannot
            # be read.
            def reply(payload)
                path = payload["transcript_path"].to_s
                return "" unless File.file?(path)

                LastReply.read(path)
            rescue SystemCallError
                ""
            end

            # [[address, ledger id, {id => title}]] of FOUND.
            def ledgers(found)
                found.map do |ledger|
                    [ledger.address, ledger.snapshot.ledger_id,
                     Text::Titled.titles(ledger.snapshot)]
                end
            end

            # The stop sent back naming each of BARE with its title, each
            # recorded.
            def send_back(payload, bare)
                list = bare.map { "#{it.code} (#{it.title})" }.uniq.join(", ")
                record(payload, bare)
                Outcomes.hook("titled-codes", payload, "sent-back",
                              "bare: #{bare.map(&:code).uniq.join(", ")}")
                Answer.refuse("codes without their title (never bare): " \
                              "#{list}; write each with its title in the " \
                              "same sentence or in brackets right after it; " \
                              "a code that is none of these items' is a " \
                              "false positive: ledger code-false-positive " \
                              "PATH CODE WHY")
            end

            # One `replies.code-untitled` row per bare code and ledger.
            def record(payload, bare)
                bare.each do |item|
                    ThreadsEvents.record(
                        mechanism: "replies", event: "code-untitled",
                        ref: item.code, detail: item.title,
                        ledger_id: item.ledger_id, path: Journal.path,
                        session: Outcomes.session(payload), err: nil
                    )
                end
            end

            def through(payload, why)
                Outcomes.hook("titled-codes", payload, "let-through", why)
                Answer.pass
            end
        end
    end
end
