# frozen_string_literal: true

require_relative "clock"
require_relative "helpers"
require_relative "index_goal_rows"
require_relative "index_say"
require_relative "index_tree"

module LedgerViewer
    module Render
        # The tree of the index drawn: a row for each project family and
        # each ledger (IndexGoalRows draws the goals under it), the
        # figures of a row by the one roll-up rule (IndexSay).
        class IndexRows
            def initialize(view)
                @view = view
                @goals = IndexGoalRows.new(view, method(:branch))
            end

            # The rows of ROOTS (IndexTree.build), as markup.
            def tree(roots)
                roots.map { it.is_a?(Family) ? family(it) : branch(it) }.join
            end

            private

            def family(family)
                branches = family.branches
                dormant = family.all.count { dormant?(it.node) }
                @view.part("family", **family_names(family, dormant),
                                     chips: family_chips(family),
                                     members: branches.map { branch(it) }.join)
            end

            def family_names(family, dormant)
                lids = family.branches.map { it.node.lid }
                { key: "f:#{lids.min}", name: family.name,
                  place: family.place, count: lids.length,
                  dormant: (dormant if dormant.positive?),
                  title: family.branches.map { title(it.node) }.join(" · ") }
            end

            def family_chips(family)
                @view.chips(family.own_figures, family.sub_figures,
                            family.below.length)
            end

            def branch(branch, via = nil)
                node = branch.node
                @view.part("node", **names(node, via), **links(node),
                                   chips: chips(branch),
                                   goals: @goals.goals(branch),
                                   loose: @goals.loose(branch),
                                   related: related(node))
            end

            def names(node, via)
                dormant = (@view.age(node.updated) if dormant?(node))
                { node:, via:, key: "n:#{node.lid}", open: false, dormant:,
                  title: title(node), pin_at: pin_at(node) }
            end

            def links(node)
                step = node.step
                pin = node.pin
                { step_link: (@view.link(node.lid, step[:id]) if step),
                  pin_link: (@view.link(node.lid, pin[:id]) if pin) }
            end

            def chips(branch)
                @view.chips(branch.node.figures, branch.sub_figures,
                            branch.below.length)
            end

            def dormant?(node)
                IndexSay.dormant?(node.updated, node.figures.waiting,
                                  @view.now)
            end

            # The goal the ledger names itself by, and how many others are
            # live.
            def title(node)
                return "no live goal" unless node.root

                more = node.more
                return node.root if more.zero?

                "#{node.root} · +#{more} live goal#{Helpers.plural(more)}"
            end

            def pin_at(node)
                IndexSay.when(node.pin[:at], @view.now) if node.pin
            end

            # The ledgers this one is related to, as links.
            def related(node)
                node.related.map { related_link(it) }.join(", ")
            end

            def related_link(link)
                name = Text.escape(Clock.short(link["address"]))
                return "#{name} (closed)" if link["closed"]

                url = Ledgers.url_id(link["address"])
                %(<a href="/l/#{url}">#{name}</a>)
            end
        end
    end
end
