# frozen_string_literal: true

module LedgerViewer
    module Render
        # What the ledger holds of an item's place in the tree, for the
        # threads tree (ThreadsTree mixes it in): its parent edge, its next
        # step and its return point, read from the `tree` of the document
        # (`@tree`, by id). An item the ledger gives no parent stands
        # where the tree puts it for want of one.
        module ThreadsEdges
            private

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
