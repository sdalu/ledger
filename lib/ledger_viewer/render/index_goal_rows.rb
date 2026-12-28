# frozen_string_literal: true

require_relative "index_figures"
require_relative "index_say"

module LedgerViewer
    module Render
        # The live goals of a ledger as child rows of its row, each with
        # the merged page's counts and what sits under it: a subproject
        # under the goal it serves rolls up into the goal's row by the one
        # rule (IndexSay), the subprojects under no live goal go after
        # the goals.
        class IndexGoalRows
            # `view` an IndexView; `draw` draws a Branch as a row, given
            # the words that say how it sits ("subproject of ...").
            def initialize(view, draw)
                @view = view
                @draw = draw
            end

            # The goals of BRANCH, as markup.
            def goals(branch)
                node = branch.node
                return %(<p class="muted">No live goal.</p>) if
                    node.goals.empty?

                rows = node.goals.map { goal(branch, it) }.join
                %(<ul class="goals">#{rows}</ul>)
            end

            # The subprojects of BRANCH under none of its live goals.
            def loose(branch)
                subs = branch.loose
                return "" if subs.empty?

                rows = nested(branch, subs)
                %(<h4>Subprojects</h4><ul class="nested">#{rows}</ul>)
            end

            private

            def goal(branch, goal)
                subs = branch.under_goal(goal.id)
                @view.part("goal", goal:, subs: nested(branch, subs),
                                   state: branch.node.states[goal.id],
                                   link: @view.link(branch.node.lid, goal.id),
                                   counts: counts(goal.counts),
                                   chips: chips(goal, subs))
            end

            # What waits under the goal, then what its subprojects add.
            def chips(goal, subs)
                own = Figures.new(goal.counts[:owed], nil, 0, 0, 0, 0)
                below = subs.flat_map(&:all)
                sub = below.map { it.node.figures }.reduce(Figures.none, :plus)
                said = IndexSay.waiting(own, sub, below.length, @view.now)
                @view.part("chips", chips: said)
            end

            # What the merged page counts, said once per goal.
            def counts(counts)
                said = [("#{counts[:verified]}/#{counts[:pieces]} verified" if
                         counts[:pieces].positive?),
                        ("#{counts[:kept]} kept" if counts[:kept].positive?),
                        ("#{counts[:crit_met]}/#{counts[:crit]} criteria" if
                         counts[:crit].positive?)].compact
                said.empty? ? "" : "#{said.join(" · ")} · "
            end

            def nested(parent, subs)
                subs.map { @draw.call(it, via(parent, it)) }.join
            end

            def via(parent, sub)
                goal = sub.node.up["goal"]
                "subproject of #{parent.node.name}#{" · #{goal}" if goal}"
            end
        end
    end
end
