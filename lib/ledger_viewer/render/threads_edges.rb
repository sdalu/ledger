# frozen_string_literal: true

require "time"

require_relative "thread_state"

module LedgerViewer
    module Render
        # What the ledger holds of an item's place in the tree, for the
        # threads tree (ThreadsTree mixes it in): its parent edge, its next
        # step and its return point, read from the `tree` of the document
        # (`@tree`, by id), and its trigger. An item the ledger gives no
        # parent stands where the tree puts it for want of one.
        module ThreadsEdges
            # `{spec, state, at}` of the trigger of ID (state armed, fired,
            # picked or folded; `at` the ms of its arming, its fire or its
            # pick), nil for none.
            def trigger_of(id)
                held = own(id, "trigger") or return

                state = held.fetch("state")
                at = held["picked_at"] || held["fired_at"] || held["armed_at"]
                { spec: held.fetch("spec"), state:,
                  at: at && (Time.iso8601(at).to_f * 1000).round }
            end

            # `[{rule, text}]` the thread rules raise on the item ID
            # (ThreadFlags), empty for none; the words are the ledger's.
            # A kept piece with no evidence that stands live for it carries
            # one more, the tree's own.
            def flags_of(id)
                held = (own(id, "flags") || []).map do |flag|
                    { rule: flag.fetch("rule"), text: flag.fetch("text") }
                end
                unproven.include?(id) ? [*held, ThreadState::UNPROVEN] : held
            end

            private

            # The ids of the pieces kept with no evidence that stand live
            # for it (one waiting for a word stands waiting).
            def unproven
                @unproven ||= @reading.pieces.select { stands_live?(it) }
                                      .to_set { it["id"] }
            end

            def stands_live?(piece)
                ThreadState.unproven?(piece) &&
                    ThreadState.of_piece(piece).first == :live
            end

            # The parent the ledger gives the item ID, else nil.
            def edge(id) = own(id, "parent")

            def own(id, key) = @tree.dig(id, key)

            # The first goal that is no other's child: where an item with no
            # parent of its own stands.
            def first_root
                @reading.goals.map { it.fetch("id") }.find { !edge(it) }
            end

            # The fields of a node the ledger decides: its parent, whether
            # the ledger gave it, its next step (`step` when the ledger holds
            # none) and its return point. `parent` is where it stands for
            # want of an edge.
            def placed(id, parent, step)
                step = own(id, "next_step") || step
                { parent: edge(id) || parent, parented: !edge(id).nil?,
                  next_step: step && squish(step),
                  return_point: own(id, "return_point") }
            end
        end
    end
end
