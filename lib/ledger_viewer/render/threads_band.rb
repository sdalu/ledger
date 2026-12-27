# frozen_string_literal: true

require_relative "closing"
require_relative "waiting_view"
require_relative "word_groups"

module LedgerViewer
    module Render
        # What the band of the ledger's page says beyond the tree, as the
        # JSON the script draws it from: the pieces in flight, the figures
        # that were the old page's tiles, the checks failing, the entries
        # sent and not filed (and which items they name), whether the
        # waker is on, the items whose fired trigger the user
        # has picked up (a note sent, not filed), for the order and the
        # risk filter of Waiting on you the rating and the place in the
        # oldest-first order of each question to answer and word to send,
        # the sets of pieces that await the same words, to give one word
        # in one request, and the standing grant with whether its Revoke
        # was sent and not filed.
        module ThreadsBand
            FIGURES = %i[pieces verified kept crit crit_met planned out
                         blocked deferred].freeze
            PICKUP = /\APick up ([GPOUZ][1-9]\d*):/

            module_function

            # WAKER_ON: whether the ledger's waker is on, which is what
            # follows its inbox for the user; `refs`, how many entries sent
            # and not filed name each item.
            def of(reading, waker_on)
                { flight: reading.flight.map { flight(it) },
                  figures: reading.figures.to_h.slice(*FIGURES),
                  fails: reading.failing.map { it.values_at(0, 1) },
                  sent: reading.said_count, pickups: pickups(reading),
                  refs: refs(reading), waker: waker_on,
                  waits: waits(reading), groups: Groups.data(reading),
                  closing: Closing.of(reading),
                  grant: reading.grant, revoking: reading.revoke_sent? }
            end

            def refs(reading)
                reading.inbox.reject { it["taken"] }
                       .filter_map { it["ref"] }.tally
            end

            def waits(reading)
                reading.waiting_on_you.each_with_index.map do |item, at|
                    { id: item["id"], risk: WaitingView.rating(item), at:,
                      since: since(reading, item) }
                end
            end

            # When the wait of a question or a word began, in ms, or nil.
            def since(reading, item)
                text = if WaitingOrder.question?(item)
                           reading.asked[item["id"]]
                       else
                           reading.word_since(item)
                       end
                text.to_s.empty? ? nil : (Time.iso8601(text).to_f * 1000).round
            end

            def flight(piece)
                doing = piece["doing"].to_s
                { id: piece["id"], title: piece["title"],
                  status: piece["status"],
                  next: doing.empty? ? piece["plan"] : doing }
            end

            def pickups(reading)
                reading.inbox.reject { it["taken"] }.filter_map do |entry|
                    entry["text"].to_s[PICKUP, 1]
                end
            end
        end
    end
end
