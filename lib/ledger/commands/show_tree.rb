# frozen_string_literal: true

require "ledger/commands/show_relations"
require "ledger/render/json"
require "ledger/tree"
require "ledger/triggers"

module Ledger
    module Commands
        # What `show PATH ID` says of an item's place in the tree (Tree),
        # as lines: its parent, next step, return point, the time it was
        # last written and its trigger with its state, then `children:`
        # with the items under it indented two spaces a level, each as
        # `ID title`.
        module ShowTree
            # Ends the Markdown with the flagged items; prepended, for
            # the command defines `markdown` itself.
            module Flagged
                private

                def markdown(snapshot) = super + flagged_text(snapshot)
            end

            # The Markdown also heads with the ledger's relations
            # (ShowRelations).
            def self.included(base)
                base.prepend(Flagged, ShowRelations::Headed)
            end

            # The time each state of a trigger is told with.
            TIMES = { "armed" => :armed_at, "fired" => :fired_at,
                      "picked" => :picked_at, "folded" => :fired_at }.freeze

            private

            # ITEM, a hash of the document, with `tree: {parent, next_step,
            # return_point, touched_at, children}` when the item has been
            # written; nil stays nil.
            def with_tree(item, snapshot, ref)
                entry = Tree.read(snapshot)[ref]
                return item unless item && entry

                derive = Derive.read(journal.db, snapshot)
                fields = Render::Json::TreeRows.new(snapshot, derive.triggers,
                                                    derive.flags).row(entry)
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
                  "last-touched" => tree[:touched_at],
                  "trigger" => trigger(tree[:trigger]) }
                    .compact.map { |key, value| "#{key}: #{value}" } +
                    flagged(tree[:flags])
            end

            # After a ledger's Markdown, `flagged: G1 side-goals, Z3
            # unopened-untouched` when the thread rules flag anything.
            def flagged_text(snapshot)
                flags = Derive.read(journal.db, snapshot).flags
                return "" if flags.empty?

                items = flags.map { "#{it.ref} #{it.rule}" }
                "\nflagged: #{items.join(", ")}\n"
            end

            # `flagged: side-goals, 4 side goals: split one …`, a line for
            # each flag the item carries.
            def flagged(flags)
                flags.map { "flagged: #{it[:rule]}, #{it[:text]}" }
            end

            # `commit (fired 2026-12-24T18:03:00+01:00)`, or armed, picked or
            # folded.
            def trigger(trigger)
                return unless trigger

                at = trigger[TIMES.fetch(trigger[:state])]
                "#{trigger[:spec]} (#{trigger[:state]} #{at})"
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
