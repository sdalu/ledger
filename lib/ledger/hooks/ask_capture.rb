# frozen_string_literal: true

require "sequel"

require "ledger/hooks/ask_candidates"
require "ledger/hooks/ledgers"
require "ledger/outcomes"
require "ledger/threads_events"
require "ledger/transcript"

module Ledger
    module Hooks
        # Stop: the user's last message, read from the session's
        # transcript, is cut into candidate asks (AskCandidates: the
        # sentences that end in `?` and those that open with an
        # imperative). A candidate is settled when an ask filed after the
        # message quotes it or a span of it, or when the session marked
        # it with `user-ask PATH --not-an-ask QUOTE`, an
        # `asks.marked-not-ask` outcome row of the session at or after
        # the message. The stop is sent back, printing each unsettled
        # candidate and the two commands, and recorded as
        # `asks.unfiled-held`. It gates and never writes a ledger. With
        # no live ledger in the session's places, no readable transcript
        # or no candidate, the stop goes through; so does the retry
        # (stop_hook_active).
        module AskCapture
            MARK = "asks.marked-not-ask"
            POLLED = "polls.typed"
            SHOWN = 8
            STEPS = "the user's last message holds asks neither filed nor " \
                    "marked as no ask:\n%<list>s\nFile each: `bin/ledger " \
                    "user-ask %<path>s TITLE --quote \"WORDS\"` (titled in " \
                    "their words, the quote theirs verbatim), or mark it: " \
                    "`bin/ledger user-ask %<path>s --not-an-ask \"WORDS\"`."

            module_function

            def call(payload)
                return through(payload, "retry") if payload["stop_hook_active"]

                found = Ledgers.read(payload, derive: false)
                return Answer.pass if found.empty?

                last = last_message(payload)
                return through(payload, "no message") unless last

                polled(last, found.first, payload)
                open = unsettled(last, found, payload)
                return through(payload, "no unsettled ask") if open.empty?

                send_back(payload, found.first, open)
            end

            # [ms, text] of the user's last message, nil without a
            # readable transcript.
            def last_message(payload)
                path = payload["transcript_path"].to_s
                File.file?(path) ? Transcript.new(path).last_message : nil
            end

            # A `polls.typed` row, once per message, when LAST holds a poll.
            def polled(last, ledger, payload)
                at, text = last
                return if AskCandidates.polls(text).empty? ||
                          marks(payload, at, POLLED).any?

                ThreadsEvents.record(
                    mechanism: "polls", event: "typed", err: nil,
                    path: Journal.path, ledger_id: ledger.snapshot.ledger_id,
                    session: Outcomes.session(payload), detail: "remains?"
                )
            end

            # The candidates of the message in LAST that no ask filed
            # since and no mark settles.
            def unsettled(last, found, payload)
                at, text = last
                quotes = filed(found, at) + marks(payload, at, MARK)
                AskCandidates.of(text).reject do |candidate|
                    quotes.any? { AskCandidates.settles?(it, candidate) }
                end
            end

            # The quotes of the asks FOUND filed after AT.
            def filed(found, at)
                found.flat_map { it.snapshot.asks }
                     .select { it[:asked_at] > at }.map { it[:quote] }
            end

            # The details of the session's rows RULE at or after AT.
            def marks(payload, at, rule)
                session = Outcomes.session(payload) or return []
                path = Journal.path
                return [] unless File.file?(path)

                db = Sequel.sqlite(path, readonly: true)
                db[:outcomes].where(kind: ThreadsEvents::KIND, rule:,
                                    session:)
                             .where(Sequel[:at] >= at).select_map(:detail)
            ensure
                db&.disconnect
            end

            def send_back(payload, ledger, open)
                list = open.first(SHOWN).map { "  - #{it}" }
                list << "  - and #{open.size - SHOWN} more" if
                    open.size > SHOWN
                Outcomes.hook("ask-capture", payload, "sent-back",
                              "#{open.size} unsettled")
                record(payload, ledger, open)
                Answer.refuse(format(STEPS, list: list.join("\n"),
                                            path: ledger.address))
            end

            # The `asks.unfiled-held` row, in the hook's journal.
            def record(payload, ledger, open)
                ThreadsEvents.record(
                    mechanism: "asks", event: "unfiled-held", err: nil,
                    path: Journal.path, ledger_id: ledger.snapshot.ledger_id,
                    session: Outcomes.session(payload),
                    detail: "#{open.size} unsettled"
                )
            end

            def through(payload, why)
                Outcomes.hook("ask-capture", payload, "let-through", why)
                Answer.pass
            end
        end
    end
end
