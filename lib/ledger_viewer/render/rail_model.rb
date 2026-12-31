# frozen_string_literal: true

require_relative "index_summary"
require_relative "index_tree"

module LedgerViewer
    module Render
        # What the rail needs of the index's nodes beyond the nodes
        # themselves, so that public/rail.js only draws: the ledgers as
        # the tree the rail shows, and the order of the collapsed squares,
        # of what waits and of Resume. Each list names ledgers by their
        # lid; the node of each is in the model's `ledgers`.
        module RailModel
            module_function

            # The `rail` of the index's model (IndexModel) of NODES.
            def of(nodes)
                roots = IndexTree.build(nodes)
                { tree: roots.map { tree(it) }, minis: minis(nodes),
                  queue: queue(nodes), resume: resume(nodes, roots) }
            end

            # A ledger as {lid:, subs:}; the ledgers of one place that
            # have no relation among them as {family:, branches:}.
            def tree(item)
                case item
                when Family
                    { family: item.name,
                      branches: item.branches.map { tree(it) } }
                else
                    { lid: item.node.lid, subs: item.subs.map { tree(it) } }
                end
            end

            # The ledgers, the newest write first.
            def minis(nodes)
                nodes.sort_by { -it.updated.to_f }.map(&:lid)
            end

            # The ledgers with something owed, the one moved last first.
            def queue(nodes)
                nodes.select { it.figures.waiting.positive? }
                     .sort_by { -it.waits.owed.first.moved.to_f }.map(&:lid)
            end

            # The last item written in each project: {name:, lid:}, the
            # item being the `pin` of that ledger's node.
            def resume(nodes, roots)
                IndexSummary.new(nodes, roots).resume.map do |found|
                    { name: found.name, lid: found.node.lid }
                end
            end
        end
    end
end
