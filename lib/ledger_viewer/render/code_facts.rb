# frozen_string_literal: true

require "time"

require_relative "reading"
require_relative "text"
require_relative "threads_tree"
require_relative "work_risk"

module LedgerViewer
    module Render
        # What the tip of an item's code says of the item, by id: the facts
        # of every node of a ThreadsTree as the keywords of ItemCode::Look,
        # for the codes of the pages the server draws and for the nodes
        # the page's script draws codes from.
        module CodeFacts
            PLAN_WIDTH = 80

            module_function

            # {id => {state:, title:, reason:, next_step:, touched:, and for
            # a piece risk:, plan:}}; what an item lacks is left out.
            def of(tree)
                pieces = tree.reading.pieces.to_h { [it["id"], it] }
                tree.nodes.to_h do |node|
                    own = piece_facts(pieces[node.id])
                    [node.id, node_facts(node).merge(own)]
                end
            end

            # The same for the ledger `entry` of `ledgers` (Ledgers), whose
            # document is `data`.
            def read(ledgers, entry, data)
                of(ThreadsTree.new(Reading.new(data),
                                   ledgers.threads_facts(entry)))
            end

            def node_facts(node)
                { state: node.word, title: node.title, reason: node.reason,
                  next_step: node.next_step,
                  touched: node.touched&.getutc&.iso8601(3) }.compact
            end

            # A piece's work risk rating and the first line of its plan.
            def piece_facts(piece)
                return {} unless piece

                rating = Text.risk_rating(WorkRisk.text(piece)).first
                { risk: rating, plan: plan_line(piece["plan"]) }.compact
            end

            def plan_line(plan)
                lines = Text.splitlines(plan.to_s).map { Text.strip(it) }
                line = lines.find { !it.empty? }
                line && Text.shorten(line, PLAN_WIDTH)
            end
        end
    end
end
