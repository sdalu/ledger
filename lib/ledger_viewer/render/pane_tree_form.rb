# frozen_string_literal: true

require "ledger/triggers"

require_relative "pane_draw"
require_relative "pane_tree"
require_relative "text"

module LedgerViewer
    module Render
        # The tree actions of an item's pane (PaneTree says which the item
        # takes): the buttons, and a form for each posting one entry of
        # Ledger::InboxAction to /say, or a line saying the action is sent
        # and not filed.
        class PaneTreeForm
            include PaneDraw

            # The field each action needs filled before a send.
            REQUIRED = { "not-a-thread" => "text", "open-here" => "text",
                         "park" => "trigger" }.freeze
            WATCHED = %i[piece question].freeze
            # What a noticed line will be offered, and why it is not yet.
            LATER = %w[Open Keep].freeze
            LATER_WHY = "opening a noticed line as a thread or keeping it " \
                        "comes with P37"

            # `ids`: lid, token, node, row, entries, text, done.
            def initialize(views, scope, tree, ids)
                @views = views
                @scope = scope
                @tree = tree
                @ids = ids
                @node = ids.fetch(:node)
            end

            def html
                draw("pane_tree", actions: list.actions, **locals(list))
            end

            # The buttons a noticed line leads its pane with: the actions
            # the tool takes today on it (not a thread, re-parent), and
            # open and keep, which it does not take yet, disabled and
            # saying so.
            def triage
                by = list.actions.to_h { [it.name, it] }
                draw("pane_noticed", drop: by.fetch("not-a-thread"),
                                     reparent: by.fetch("re-parent"),
                                     sent:, later: LATER, reason: LATER_WHY)
            end

            private

            def list
                PaneTree.new(@node, @tree, @ids.fetch(:row),
                             done: @ids.fetch(:done))
            end

            def locals(list)
                { parents: list.parents(only: %i[goal piece question]),
                  same: list.parents(same_kind: true), asks: list.asks,
                  watched:, statuses:, triggers: PaneTree::TRIGGERS,
                  required: REQUIRED, current: @node.parent,
                  kind_name: PaneTree::LETTERS.fetch(@node.id[0]),
                  return_point:, sent: }
            end

            def return_point
                point = @node.return_point
                point && @tree[point] && @ids[:text].link(point)
            end

            # The tree entries sent and not filed on this item, by action.
            def sent
                pending.select { it.kind.start_with?("tree:") }
                       .to_h { [it.kind.delete_prefix("tree:"), it] }
            end

            def watched
                @tree.nodes.filter_map do |node|
                    next unless WATCHED.include?(node.kind)

                    [node.id, "#{node.id} #{Text.shorten(node.title, 46)}"]
                end
            end

            # [status, the letter of its item] of the state trigger.
            def statuses
                [*Ledger::Triggers::PIECE_STATES.map { [it, "P"] },
                 *Ledger::Triggers::QUESTION_STATES.map { [it, "O"] }]
            end
        end
    end
end
