# frozen_string_literal: true

require_relative "index_figures"
require_relative "index_node"

module LedgerViewer
    module Render
        # A ledger and the ledgers under it (its subprojects, by the
        # stored relation), each a Branch of its own.
        Branch = Data.define(:node, :subs) do
            # This branch and every one below it.
            def all = [self, *below]

            # Every branch below this one, at any depth.
            def below = subs.flat_map(&:all)

            # What the ledgers below add up to: the part of a row's
            # roll-up after its own figures.
            def sub_figures
                below.map { it.node.figures }.reduce(Figures.none, :plus)
            end

            def newest = all.map { it.node.updated }.max

            # The branches under the goal GOAL of this ledger.
            def under_goal(goal) = subs.select { goal_of(it) == goal }

            # The branches under no live goal of this ledger: under it.
            def loose
                live = node.goals.map(&:id)
                subs.reject { live.include?(goal_of(it)) }
            end

            private

            def goal_of(branch) = branch.node.up&.fetch("goal")
        end

        # Ledgers in one place that are no one's subproject and have no
        # relation drawn between them: siblings, one row over them.
        Family = Data.define(:name, :place, :branches) do
            def all = branches.flat_map(&:all)

            def below = branches.flat_map(&:below)

            def own_figures
                branches.map { it.node.figures }.reduce(Figures.none, :plus)
            end

            def sub_figures
                branches.map(&:sub_figures).reduce(Figures.none, :plus)
            end

            def newest = branches.map(&:newest).max
        end

        # The ledgers of the journal as a tree: a ledger under the one its
        # stored relation names (when that one is live), the others at the
        # top, those in one place with no relation among them gathered in
        # a Family, the newest write first.
        module IndexTree
            module_function

            # NODES (IndexNode::Node); the list of Branch and Family.
            def build(nodes)
                kids = nodes.group_by { up(it, nodes) }
                top = kids.fetch(nil, []).map { branch(it, kids) }
                families(top).sort_by(&:newest).reverse
            end

            # The ledger row id of NODE's live parent, or nil.
            def up(node, nodes)
                id = node.up&.fetch("id")
                id if nodes.any? { it.ledger_id == id }
            end

            def branch(node, kids)
                subs = kids.fetch(node.ledger_id, []).map { branch(it, kids) }
                Branch.new(node:, subs:)
            end

            # The branches in one place and one only are drawn apart; two
            # or more, as one Family of siblings.
            def families(top)
                top.group_by { it.node.place }.flat_map do |place, group|
                    next group if group.length == 1

                    [family(place, group)]
                end
            end

            # The siblings of one place: the ledger with no suffix first.
            def family(place, group)
                branches = group.sort_by do |branch|
                    name = branch.node.name
                    [name.include?("·") ? 1 : 0, name]
                end
                name = branches.first.node.name.split(" · ").first
                Family.new(name:, place:, branches:)
            end
        end
    end
end
