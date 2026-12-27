# frozen_string_literal: true

require "ledger/inbox_action"
require "ledger/inbox_action_show"

require_relative "pane_tree_why"
require_relative "text"

module LedgerViewer
    module Render
        # The tree actions of one item's pane: for each kind of
        # Ledger::InboxAction, whether this item takes it (and the reason
        # when it does not, as SayTree would refuse it) and the fields of
        # its form, the choices of each drawn from the tree. Read by the
        # pane's template; the form posts to /say.
        class PaneTree
            LABELS = { "re-parent" => "Re-parent", "park" => "Park",
                       "merge" => "Merge", "not-a-thread" => "Not a thread",
                       "open-here" => "Open a thread here",
                       "done-and-back" => "Done and back",
                       "supersede" => "Supersede", "open" => "Open",
                       "keep" => "Keep", "acted-on" => "Acted on" }.freeze
            LETTERS = { "G" => "goal", "P" => "piece", "O" => "question",
                        "U" => "ask", "Z" => "noticed line" }.freeze
            # What a confirm says: the actions that cannot be taken back
            # by the user alone.
            CONFIRM = { "merge" => "Merge joins the two threads; the " \
                                   "session files it with ledger merge." }
                      .freeze
            DROPPABLE = %w[planned blocked deferred].freeze
            TRIGGERS = [["state", "an item reaching a status (state)"],
                        ["commit", "a commit landing (commit)"],
                        ["peer", "a peer session writing (peer)"],
                        ["session", "a session seen in a place (session)"],
                        ["date", "a date (date)"]].freeze
            STATUSES = %w[planned out back blocked verified kept deferred
                          dropped obsolete].freeze

            # One action: `name`, its `label`, the `reason` it is refused
            # for this item (nil when taken), its `command` as a session
            # files it.
            Action = Data.define(:name, :label, :reason, :command, :confirm)

            # `node` the item (a ThreadsTree::Node), `tree` the tree,
            # `row` its row of the document, `done` whether it is
            # settled.
            def initialize(node, tree, row, done:)
                @node = node
                @tree = tree
                @row = row
                @done = done
            end

            # Those on an item: the ledger's own, the Revoke, are the band's.
            def actions
                Ledger::InboxAction::ON_ITEMS.map { action(*it) }
            end

            # The threads a thread may go under or into: a goal, a piece
            # or a question not settled, not the item nor anything below
            # it; [[id, label]].
            def parents(same_kind: false, only: nil)
                bad = [@node.id, *below(@node)]
                @tree.nodes.filter_map do |other|
                    next if bad.include?(other.id) || !parent?(other, same_kind)
                    next if only && !only.include?(other.kind)

                    [other.id, "#{other.id} #{Text.shorten(other.title, 52)}"]
                end
            end

            # The other asks, for a supersede: [[id, label]].
            def asks
                @tree.nodes.filter_map do |other|
                    next unless other.kind == :ask && other.id != @node.id

                    [other.id, "#{other.id} #{Text.shorten(other.title, 52)}"]
                end
            end

            private

            def action(name, kind)
                reason = refusal(name, kind)
                Action.new(name:, label: LABELS.fetch(name), reason:,
                           command: reason ? nil : command(name),
                           confirm: CONFIRM[name])
            end

            # Why the action is not offered on this item, in the words
            # SayTree refuses it in; nil when it is.
            def refusal(name, kind)
                letter = @node.id[0]
                return only(kind, letter) unless kind.items.include?(letter)
                return "#{@node.id} is #{@node.state}: it takes no action" if
                    @done

                special(name)
            end

            def only(kind, letter)
                "takes #{kind.items.map { LETTERS[it] }.join(", ")}, " \
                    "not #{LETTERS[letter]}s"
            end

            def special(name)
                case name
                when "not-a-thread" then droppable
                when "done-and-back" then unparented
                when "supersede" then lone
                when "keep" then PaneTreeWhy.keep(@node, @row)
                when "acted-on" then PaneTreeWhy.acted_on(@node, @row)
                end
            end

            def lone
                "no other ask to replace it" if asks.empty?
            end

            def unparented
                return if @node.parented

                "#{@node.id} sits under no filed thread"
            end

            def droppable
                status = @row && @row["status"]
                return unless @node.id.start_with?("P") &&
                              !DROPPABLE.include?(status)

                "only a piece still planned is taken out of the threads"
            end

            def parent?(other, same_kind)
                return false unless %i[goal piece question].include?(other.kind)
                return false if %i[done dropped].include?(other.state)

                !same_kind || other.kind == @node.kind
            end

            def below(node)
                @tree.children(node).flat_map { [it.id, *below(it)] }
            end

            # The command that files the action, as `ledger inbox` lists
            # it for a sample entry of this item.
            def command(name)
                sample = { "action" => name, "item" => @node.id,
                           "parent" => "NEW", "trigger" => "TRIGGER",
                           "into" => "TARGET", "by" => "U<n>",
                           "text" => "TEXT" }
                Ledger::InboxActionShow.commands(sample, 0)
                                       .map { it.sub(/ --take N0\z/, "") }
            end
        end
    end
end
