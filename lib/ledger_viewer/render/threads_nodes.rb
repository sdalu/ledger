# frozen_string_literal: true

require_relative "code_facts"
require_relative "threads_waits"

module LedgerViewer
    module Render
        # The nodes of a ThreadsTree as the page's script reads them: the
        # node, the trigger its thread holds (nil for none), the flags the
        # ledger raises on it, the ids it waits on (ThreadsWaits) and, for a
        # piece, the risk and plan its code says (CodeFacts).
        module ThreadsNodes
            module_function

            # Every node of `tree`, in the outline's order.
            def of(tree)
                facts = CodeFacts.of(tree)
                waits = ThreadsWaits.of(tree.reading)
                tree.nodes.map do |node|
                    node(node).merge(held(tree, node.id),
                                     facts.fetch(node.id).slice(:risk, :plan),
                                     waits: waits.fetch(node.id, []))
                end
            end

            # What the ledger holds on the item `id` beside its node.
            def held(tree, id)
                { trigger: tree.trigger_of(id), flags: tree.flags_of(id),
                  attach: tree.reading.attachments_of(id) }
            end

            def node(node)
                { id: node.id, kind: node.kind, title: node.title,
                  state: node.state, parent: node.parent,
                  parented: node.parented, children: node.children,
                  next: node.next_step, ret: node.return_point,
                  reason: node.reason, inside: node.open_inside,
                  opened: ms(node.opened),
                  touched: ms(node.touched), unread: node.unread }
            end

            def ms(time) = time && (time.to_f * 1000).round
        end
    end
end
