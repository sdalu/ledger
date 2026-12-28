# frozen_string_literal: true

require_relative "../say_tree_items"
require_relative "age"
require_relative "pane_age"
require_relative "pane_entries"
require_relative "pane_forms"
require_relative "pane_kinds"
require_relative "pane_stands"
require_relative "pane_text"
require_relative "state_words"
require_relative "text"
require_relative "why"

module LedgerViewer
    module Render
        # The pane of one item of the ledger page (GET /l/ID/pane/ITEM): a
        # fragment, drawn for every kind of item (goal, piece, question,
        # ask, noticed line), that the page puts beside the views (under
        # them on a phone). The case, the answer or the choices come
        # first, then where the item stands, then the folds, the comment
        # and the tree actions. Every form in it posts to /say; its
        # state (sent, filed) is the ledger's inbox's, so a reload
        # finds it as it was. Read only: it changes nothing.
        class ThreadsPane
            include PaneKinds

            KIND_NAMES = { goal: "goal", piece: "piece", question: "question",
                           ask: "ask", noticed: "noticed line" }.freeze

            # `reading` the ledger's Reading, `tree` its ThreadsTree, `ids`
            # the ledger's `lid`, the form `token` and `mockups`, the
            # Mockups that draw its pictures.
            def initialize(views, scope, reading, tree, ids)
                @views = views
                @reading = reading
                @tree = tree
                @scope = scope.page(titles_of(tree),
                                    states: StateWords.of(tree))
                @lid = ids.fetch(:lid)
                @token = ids.fetch(:token)
                @mockups = ids.fetch(:mockups)
                @text = PaneText.new(@scope)
            end

            # The fragment for item `id`, or nil when the ledger has none.
            def html(id)
                node = @tree[id] or return
                @node = node
                @row = row_of(node)
                @entries = PaneEntries.of(@reading.inbox, id)
                @empties = []
                @forms = PaneForms.new(@views, @scope, @reading, @tree,
                                       ids(node))
                Age.mark(@views.render("ledger/pane", @scope, locals,
                                       verbatim: true))
            end

            private

            # What each item of the tree is called and stands in, for the
            # codes the pane draws.
            def titles_of(tree) = tree.nodes.to_h { [it.id, it.title] }

            def ids(node)
                { lid: @lid, token: @token, node:, row: @row,
                  entries: @entries, text: @text, done: done?(node),
                  mockups: @mockups }
            end

            def locals
                { id: @node.id, kind: @node.kind, state: @node.state, why:,
                  kind_name: KIND_NAMES.fetch(@node.kind), title: @node.title,
                  owes:, age: PaneAge.line(@reading, @node, @row), marks:,
                  lead:, sections:, after:,
                  stands:, folds:, empties: @empties, comment: @forms.comment,
                  tree: @forms.tree }
            end

            def stands
                PaneStands.new(@views, @scope, @tree, @text, @reading)
                          .html(@node, @row)
            end

            # The named link to the links page of the item, if it has one.
            def why = Why.link(@lid, @node.id)

            # Who owes what, in words; the fired trigger's included.
            def owes
                words = @node.reason.to_s
                words = "the session's turn: #{words}" if live_ask?
                @text.html(words)
            end

            def live_ask? = @node.kind == :ask && @row["state"] == "asked"

            def marks
                list = []
                list << "&#x2731; unread" if @node.unread
                sent = @entries.reject(&:taken)
                list << "&#x25B2; #{sent.length} sent, not filed" unless
                    sent.empty?
                list + @tree.flags_of(@node.id).map do |flag|
                    "&#x2691; #{Text.escape(flag[:text])}"
                end
            end

            def row_of(node)
                id = node.id
                return noticed_row(node) if node.kind == :noticed
                rows = { goal: @reading.goals, piece: @reading.pieces,
                         question: [*@reading.questions,
                                    *@reading.closed_questions],
                         ask: @reading.asks }.fetch(node.kind, [])
                rows.find { it["id"] == id } ||
                    { "id" => id, "line" => node.title }
            end

            # The noticed line as the pane reads it: its words as the tree
            # gives them, and the user's reason when they kept it.
            def noticed_row(node)
                kept = @reading.noticed_items.find { it["id"] == node.id }
                { "id" => node.id, "line" => node.title,
                  "kept_why" => kept&.fetch("kept_why", nil) }
            end

            # Whether the tool takes no action on it (SayTreeItems):
            # a piece settled or given up, a question answered, a goal
            # done, an ask replaced.
            def done?(node)
                case node.kind
                when :ask then node.state == :dropped
                when :noticed then false
                when :piece then settled?
                else %i[done dropped].include?(node.state)
                end
            end

            def settled?
                @row["settled"] || SayTreeItems::GONE.include?(@row["status"])
            end
        end
    end
end
