# frozen_string_literal: true

require "ledger/relations"

module Ledger
    # What a write does to the ledger's relations (Relations): its parent
    # set, changed or taken off, a related link made or removed. The caller
    # holds the write (a Change); every row goes through it, so the event
    # carries it and undo takes it back.
    #
    #     RelationsWrite.new(change).parent("L3:G2")
    #     RelationsWrite.new(change).relate("/work/x/LEDGER.md")
    class RelationsWrite
        def initialize(change)
            @change = change
            @db = change.db
            @id = change.ledger_id
        end

        # The parent TEXT names (`LEDGER` or `LEDGER:G<n>`, a ledger by
        # address or `L<id>`): made, or changed when there is one; `none`
        # takes it off. Refused for the ledger itself, a closed ledger, a
        # ledger under this one, and a goal that is done or not there.
        def parent(text)
            old = own.find { it[:kind] == "parent" }
            return unparent(old) if text == "none"

            ledger, goal = Relations.split(text)
            other = ledger_of(ledger, "parent")
            refuse_parent!(other)
            columns = { other_id: other[:id], goal_id: goal_id(other, goal) }
            return @change.update(:ledger_relations, old[:id], **columns) if old

            @change.insert(:ledger_relations, kind: "parent", **columns)
        end

        # A related link to the ledger TEXT names, set from this one.
        def relate(text)
            other = ledger_of(text, "related")
            refuse_other!(other, "related to")
            if linked?(other)
                raise Refused, "#{label(other)} is already related to this " \
                               "ledger"
            end
            @change.insert(:ledger_relations, kind: "related",
                                              other_id: other[:id])
        end

        # The related link to the ledger TEXT names, taken off. A link set
        # from the other end is that ledger's to remove.
        def unrelate(text)
            other = ledger_of(text, "related")
            row = own.find do |link|
                link[:kind] == "related" && link[:other_id] == other[:id]
            end
            return @change.delete(:ledger_relations, row[:id]) if row

            unless linked?(other)
                raise Refused, "#{label(other)} is not related to this ledger"
            end

            raise Refused, "#{label(other)} set the link: run `under " \
                           "#{Address.of(other)} --unrelated L#{@id}` there"
        end

        private

        def own = @db[:ledger_relations].where(ledger_id: @id).all

        def unparent(old)
            raise Refused, "this ledger has no parent" unless old

            @change.delete(:ledger_relations, old[:id])
        end

        def ledger_of(text, what)
            Relations.resolve(@db, text)
        rescue Unknown => e
            raise Refused.new("#{what}: #{e.message}", rule: "ledger-unknown")
        end

        def label(row) = "L#{row[:id]} (#{Address.of(row)})"

        def refuse_other!(other, what)
            if other[:id] == @id
                raise Refused.new("a ledger is not #{what} itself",
                                  rule: "ledger-self")
            end
            return unless other[:closed_at]

            raise Refused.new("#{label(other)} is closed: name a live " \
                              "ledger", rule: "ledger-closed")
        end

        def refuse_parent!(other)
            refuse_other!(other, "under")
            return unless Relations.above(@db, other[:id]).include?(@id)

            raise Refused.new("#{label(other)} is under this ledger " \
                              "already: putting this one under it would " \
                              "make a loop", rule: "ledger-loop")
        end

        # The goals row of G<n> of OTHER, nil when no goal is named.
        def goal_id(other, number)
            return unless number

            goal = @db[:goals].where(ledger_id: other[:id], n: number).first
            unless goal
                raise Refused.new("#{label(other)} has no G#{number}",
                                  rule: "goal-unknown")
            end
            return goal[:id] unless goal[:done_at]

            raise Refused.new("G#{number} of #{label(other)} is done: no " \
                              "ledger is put under a finished goal",
                              rule: "goal-done")
        end

        # Whether a related link joins this ledger and OTHER, from either
        # end.
        def linked?(other)
            @db[:ledger_relations].where(kind: "related")
                                  .where(Sequel.|({ ledger_id: @id,
                                                    other_id: other[:id] },
                                                  { ledger_id: other[:id],
                                                    other_id: @id })).any?
        end
    end
end
