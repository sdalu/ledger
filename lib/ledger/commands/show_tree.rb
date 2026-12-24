# frozen_string_literal: true

require "ledger/render/json"
require "ledger/tree"

module Ledger
    module Commands
        # What `show PATH ID` says of an item's place in the tree (Tree),
        # as lines: its parent, next step, return point and the time it
        # was last written, then `children:` with the items under it
        # indented two spaces a level, each as `ID title`.
        module ShowTree
            private

            # ITEM, a hash of the document, with `tree: {parent, next_step,
            # return_point, touched_at, children}` when the item has been
            # written; nil stays nil.
            def with_tree(item, snapshot, ref)
                entry = Tree.read(snapshot)[ref]
                return item unless item && entry

                fields = Render::Json::TreeRows.new(snapshot).row(entry)
                children = Tree.below(snapshot, ref)
                item.merge(tree: fields.except(:id).merge(children:))
            end

            def tree_lines(item)
                tree = item[:tree] or return []

                [*fields(tree), *children(tree[:children], 1).then do |rows|
                    rows.empty? ? rows : ["children:", *rows]
                end]
            end

            def fields(tree)
                { "parent" => tree[:parent], "next-step" => tree[:next_step],
                  "return-point" => tree[:return_point],
                  "last-touched" => tree[:touched_at] }
                    .compact.map { |key, value| "#{key}: #{value}" }
            end

            def children(list, depth)
                list.flat_map do |child|
                    ["#{"  " * depth}#{child[:id]} #{child[:title]}",
                     *children(child[:children], depth + 1)]
                end
            end
        end
    end
end
