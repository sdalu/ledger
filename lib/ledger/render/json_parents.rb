# frozen_string_literal: true

require "ledger/tree"

module Ledger
    module Render
        class Json
            # The parent of each item (Tree): `parent`, the id of the item
            # it sits under or null, set right after the `id` of a goal,
            # piece, question or ask, and `noticed_items`, the live noticed
            # lines as `{id, parent, line}` and, for a line the user kept,
            # `kept_why` (`noticed` keeps them as plain words).
            class Parents
                def initialize(snapshot)
                    @snapshot = snapshot
                    @parents = Tree.parents(snapshot, Tree.ids(snapshot))
                end

                # ITEMS (hashes with an `id`) each with its `parent`.
                def call(items)
                    items.map do |item|
                        { id: item[:id], parent: @parents[item[:id]],
                          **item.except(:id) }
                    end
                end

                def noticed
                    @snapshot.live_noticed.map do |row|
                        id = Tree.id("Z", row)
                        { id:, parent: @parents[id], line: row[:line],
                          **row.slice(:kept_why).compact }
                    end
                end
            end
        end
    end
end
