# frozen_string_literal: true

require "ledger/tree"

module Ledger
    module Render
        class Json
            # The tree fields of every item written (Tree), in the order
            # they were first written: the id, the id it sits under, its
            # next step and return point, the time it was last written.
            class TreeRows
                def initialize(snapshot) = @snapshot = snapshot

                def call = Tree.read(@snapshot).values.map { row(it) }

                # ENTRY as its object.
                def row(entry)
                    { id: entry.id, parent: entry.parent,
                      next_step: entry.next_step,
                      return_point: entry.return_point,
                      touched_at: Json.time(entry.touched_at) }
                end
            end
        end
    end
end
