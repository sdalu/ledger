# frozen_string_literal: true

require_relative "index_tree"

module LedgerViewer
    module Render
        # What the index counts across its ledgers: what waits, what
        # moved since each was marked seen, where the session last wrote
        # (the pins), and the Resume row of each project.
        class IndexSummary
            # The newest write of a project: the ledger holding it
            # (Node), the item (`pin`, {id:, title:, at:, attach:}) and the
            # project's name.
            Pin = Data.define(:name, :node, :pin)

            # NODES, every ledger's Node; ROOTS, what IndexTree.build
            # made of them.
            def initialize(nodes, roots)
                @nodes = nodes
                @roots = roots
            end

            def waiting = @nodes.sum { it.figures.waiting }

            def ledgers_waiting = @nodes.count { it.figures.waiting.positive? }

            def oldest = @nodes.filter_map { it.figures.oldest }.min

            def held = @nodes.sum { it.waits.held.length }

            # [the entries that ask something of the user, the others]
            # that moved since the marks, counted across the ledgers.
            def moved
                marked = @nodes.filter_map(&:moved)
                [marked.sum { it.for_you.length },
                 marked.sum { it.moved.length }]
            end

            # The ledgers never marked seen: nothing is said of their moves.
            def unmarked = @nodes.select { it.moved.nil? }

            # The newest pin of all: where the user was.
            def here
                pins = @nodes.select(&:pin).map { Pin.new(it.name, it, it.pin) }
                pins.max_by { it.pin[:at] }
            end

            # One Pin per project, the newest first: the last item written
            # in it, or in any ledger under it.
            def resume
                rows = @roots.filter_map { newest(it) }
                rows.sort_by { it.pin[:at] }.reverse
            end

            private

            def newest(root)
                pins = root.all.map(&:node).select(&:pin)
                best = pins.max_by { it.pin[:at] } or return
                name = root.is_a?(Family) ? root.name : root.node.name
                Pin.new(name, best, best.pin)
            end
        end
    end
end
