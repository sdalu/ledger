# frozen_string_literal: true

module Ledger
    module ThreadFlags
        # The duplicate flag: two live ledgers at one place whose goals
        # (each its latest Goal block that sits under no other goal) say
        # the same, by title or by quote, once case, punctuation and
        # spacing are set aside. Both ledgers are flagged, each on its own
        # goal.
        module Twins
            TEXT = "same goal as %s (%s): keep one, close the other"

            module_function

            # [{id:, address:, title:, quote:}] of the other live ledgers
            # at SNAPSHOT's place that have a root Goal block.
            def read(db, snapshot)
                ledger = snapshot.ledger
                others = db[:ledgers].where(place: ledger[:place],
                                            closed_at: nil)
                                     .exclude(id: ledger[:id]).all
                return [] if others.empty?

                goals = goals(db, others)
                others.filter_map { twin(it, goals[it[:id]]&.last) }
            end

            # {ledger id => its Goal blocks that sit under no other goal},
            # in order.
            def goals(db, others)
                ids = others.map { it[:id] }
                under = db[:links].where(ledger_id: ids, kind: "parent",
                                         from_kind: "G").select(:from_row)
                db[:goals].where(ledger_id: ids).exclude(id: under).order(:id)
                          .all.group_by { it[:ledger_id] }
            end

            def twin(row, goal)
                return unless goal

                { id: row[:id], address: Address.of(row).to_s,
                  title: goal[:title], quote: goal[:quote] }
            end

            # The duplicate flag of SNAPSHOT's goal, one for each twin
            # that matches it.
            def flags(snapshot, twins)
                goal = root(snapshot) or return []

                twins.select { match?(goal, it) }.map do |twin|
                    Flag.new("duplicate-goal", "G#{goal[:n]}",
                             format(TEXT, "L#{twin[:id]}", twin[:address]))
                end
            end

            # The latest Goal block of SNAPSHOT that sits under no other.
            def root(snapshot)
                entries = Tree.read(snapshot)
                snapshot.goals.reject { entries["G#{it[:n]}"]&.parent }.last
            end

            def match?(goal, twin)
                [%i[title title], %i[quote quote]].any? do |mine, theirs|
                    words = normal(goal[mine])
                    !words.empty? && words == normal(twin[theirs])
                end
            end

            # TEXT lower-cased, every run of what is no letter or digit
            # one space.
            def normal(text)
                text.to_s.downcase.gsub(/[^\p{Alnum}]+/, " ").strip
            end
        end
    end
end
