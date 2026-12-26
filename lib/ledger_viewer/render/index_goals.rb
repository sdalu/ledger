# frozen_string_literal: true

require_relative "standing"
require_relative "text"

module LedgerViewer
    module Render
        # The live goals of a ledger as the index draws them, each with
        # the merged page's counts (pieces verified, kept, criteria met,
        # what the user owes under it), by the parents the ledger holds
        # (its `tree`), and the words the ledger's row names itself by.
        class IndexGoals
            # `counts`: {verified:, pieces:, kept:, crit_met:, crit:, owed:}.
            Goal = Data.define(:id, :title, :date, :under, :counts)

            def initialize(reading, waits)
                @reading = reading
                @waits = waits
            end

            # The live goals, in the ledger's order.
            def live
                @live ||= @reading.goals.reject { it["done"] }.map { goal(it) }
            end

            # The title the ledger's row says: the first live goal that has
            # no parent, never a done one; and how many other goals are
            # live; nil titles for a ledger with no live goal.
            def root
                found = live.find { it.under.nil? } || live.first
                [found&.title, [live.length - 1, 0].max]
            end

            # How many live pieces and open questions no goal holds: those
            # the ledger gives no parent chain to a goal.
            def not_placed
                (pieces + @reading.questions).count { placed(it["id"]).nil? }
            end

            private

            # The pieces still to do or verify, never a dropped one.
            def pieces
                @reading.pieces.reject do |piece|
                    Standing::GONE.include?(piece["status"])
                end
            end

            def goal(goal)
                id = goal["id"]
                Goal.new(id:, title: title(goal), date: goal["date"],
                         under: goal["parent"], counts: counts(id))
            end

            def title(goal)
                [goal["title"], goal["short"], goal["quote"]]
                    .map { Text.strip(it.to_s.gsub(Text::BLANKS, " ")) }
                    .find { !it.empty? } || goal["id"]
            end

            def counts(id)
                own = pieces.select { placed(it["id"]) == id }
                { pieces: own.count { it["status"] != "kept" },
                  verified: own.count { it["status"] == "verified" },
                  kept: own.count { it["status"] == "kept" },
                  owed: @waits.owed.count { placed(it.id) == id },
                  **criteria(id) }
            end

            def criteria(id)
                mine = @reading.criteria.select { it["goal"] == id }
                { crit: mine.length,
                  crit_met: mine.count { Reading::MET.include?(it["mark"]) } }
            end

            # The goal at the top of ID's parents, or nil: a goal is its
            # own, an item with no parent chain to one has none.
            def placed(id)
                seen = []
                while id && !seen.include?(id)
                    return id if id.start_with?("G")

                    seen << id
                    id = @reading.tree.dig(id, "parent")
                end
            end
        end
    end
end
