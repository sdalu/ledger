# frozen_string_literal: true

require "ledger/text/waited"

require_relative "age"
require_relative "helpers"

module LedgerViewer
    module Render
        # The words the index says its figures in. One roll-up rule for
        # every row (a ledger, a goal, a family): its own figures, then
        # "+N waiting in k subprojects" for what sits under it, so a
        # parent that is folded over a waiting subproject never says that
        # nothing waits. The states keep their glyph and their word, as
        # the merged page's: waiting, open, parked, fired, flagged.
        module IndexSay
            # A mark on a row: its css class, its words, and what follows
            # them in a lighter weight (an age, bracketed for the script).
            Chip = Data.define(:css, :text, :old)

            DORMANT_DAYS = 7

            module_function

            # The chips of a row: OWN and SUB are Figures, COUNT how many
            # ledgers SUB adds up, NOW the time its ages are said at.
            def chips(own, sub, count, now)
                said = waiting(own, sub, count, now)
                said = [Chip.new("is-none", "nothing waits on you", "")] if
                    said.empty?
                [*said, *states(own)]
            end

            # What waits, said by the one rule: the row's own, then what
            # its subprojects add; none for a row where nothing waits.
            def waiting(own, sub, count, now)
                out = []
                out << own_waiting(own, now) if own.waiting.positive?
                out << below(sub, count) if sub.waiting.positive?
                out
            end

            def own_waiting(own, now)
                Chip.new("is-waiting", "◆ #{own.waiting} waiting",
                         ago(own.oldest, now, " · oldest "))
            end

            # "+N waiting in k subprojects", the roll-up.
            def below(sub, count)
                noun = "subproject#{Helpers.plural(count)}"
                Chip.new("is-waiting",
                         "+#{sub.waiting} waiting in #{count} #{noun}", "")
            end

            def states(figures)
                [["is-open", "●", "open", figures.open],
                 ["is-parked", "‖", "parked", figures.parked],
                 ["is-fired", "▲", "fired", figures.fired],
                 ["is-flag", "⚑", "flagged", figures.flagged]]
                    .select { it.last.positive? }
                    .map do |css, glyph, word, count|
                        Chip.new(css, "#{glyph} #{count} #{word}", "")
                    end
            end

            # " · oldest 3 days" as an age the script keeps current; ""
            # for no time.
            def ago(time, now, lead)
                return "" unless time

                "#{lead}#{age(time, now)}"
            end

            # How long since TIME, as an age.
            def age(time, now)
                Age.of(Ledger::Text.span(((now - time) * 1000).to_i))
            end

            # Whether a ledger last written at UPDATED is dormant: not
            # written for a week while something waits.
            def dormant?(updated, waiting, now)
                waiting.positive? && now - updated >= DORMANT_DAYS * 86_400
            end

            # "HH:MM" for today, else "YYYY-MM-DD".
            def when(time, now)
                same = time.to_date == now.to_date
                time.localtime.strftime(same ? "%H:%M" : "%Y-%m-%d")
            end

            # The address of the item ID of the ledger LID: the answers
            # view for an ask, the outline for the rest.
            def href(lid, id, view = nil)
                view ||= id.start_with?("U") ? "answers" : "outline"
                "/l/#{lid}##{view}/#{id}"
            end
        end
    end
end
