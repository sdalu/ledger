# frozen_string_literal: true

require "ledger/text/step_risk"

require_relative "pane_draw"
require_relative "pane_tree_form"
require_relative "reading"
require_relative "terms"

module LedgerViewer
    module Render
        # The forms of one item's pane: the words a piece awaits, the
        # answer to a question, the mark on an ask's answer, the pick-up
        # of a fired trigger, the comment, and the tree actions
        # (PaneTreeForm). Each posts to /say as the forms of the old page
        # did; an entry already sent and not filed for the same thing
        # replaces its form with a line saying so, so that nothing is sent
        # twice (Say refuses a second one in any case).
        class PaneForms
            include PaneDraw

            CONFIRM = { "push" => "Push publishes the commits to origin; " \
                                  "it stays public even if reverted.",
                        "merge" => "Merge joins the branch into the main " \
                                   "line.",
                        "deploy" => "Deploy puts the build in service." }
                      .freeze

            # `ids`: lid, token, node, row, entries, text, done.
            def initialize(views, scope, reading, tree, ids)
                @views = views
                @scope = scope
                @reading = reading
                @tree = tree
                @ids = ids
                @node = ids.fetch(:node)
                @row = ids.fetch(:row)
            end

            # The buttons of the words `piece` awaits.
            def words(piece)
                names = Reading.words(piece).map(&:first)
                return "" if names.empty?

                list = names.each_with_index.map do |name, at|
                    word(name, at, piece["irreversible"])
                end
                draw("pane_words", sent: sent("word"), words: list)
            end

            # The answer form of an open question; nothing when it is
            # closed or being prepared.
            def answer(question, open:)
                return "" unless open && question["preparing"].nil?

                draw("pane_answer", sent: sent("answer"),
                                    choices: choices(question))
            end

            def read(ask)
                draw("pane_read", sent: sent("read"), state: @node.state,
                                  unread: ask["state"] == "answered")
            end

            def pickup
                point = @node.return_point
                draw("pane_pickup", sent: sent("note", "Pick up"),
                                    spec: @tree.trigger_of(@node.id)
                                               .fetch(:spec),
                                    command: pick_command,
                                    note: pick_note(point),
                                    return_point: point_link(point))
            end

            # A comment on the item where the tool takes one (a planned
            # piece, one awaiting a word, an open question), else a note
            # to the session that names it.
            def comment
                direct = direct?
                said = direct ? sent("comment") : sent("note", prefix)
                button = direct ? "Send comment" : "Send note"
                draw("pane_comment", sent: said, ref: direct, button:,
                                     question: @node.kind == :question,
                                     label: "Comment on #{@node.id}")
            end

            def tree
                PaneTreeForm.new(@views, @scope, @tree, @ids).html
            end

            # What leads the pane of a noticed line.
            def noticed
                PaneTreeForm.new(@views, @scope, @tree, @ids).triage
            end

            private

            def prefix = "On #{@node.id}:"

            # The entry of `kind` sent and not filed, whose text begins
            # `lead` when one is given.
            def sent(kind, lead = nil)
                pending.find do |entry|
                    entry.kind == kind &&
                        (lead.nil? || entry.text.start_with?(lead))
                end
            end

            def word(name, at, irreversible)
                { word: name, label: Terms::WORD_LABEL.fetch(name),
                  first: at.zero?, confirm: CONFIRM[name],
                  risk: Ledger::Text::StepRisk.of(name, irreversible:) }
            end

            # Each option's picture is its tile (Mockups#shots), drawn
            # under it as the question's card drew it.
            def choices(question)
                recommended = question["recommend"].to_s
                shots = @ids.fetch(:mockups).shots(question)
                question["choices"].map do |choice|
                    { value: choice["text"], label: choice["label"],
                      effect: choice["effect"].to_s,
                      cost: choice["cost"].to_s,
                      shot: shots.fetch(choice["text"], ""),
                      recommended: recommended.start_with?(choice["label"]) }
                end
            end

            # Whether the tool takes a comment on the item as such.
            def direct?
                case @node.kind
                when :piece then planned? || !Reading.words(@row).empty?
                when :question then open_question?
                else false
                end
            end

            def open_question?
                @reading.questions.any? { it["id"] == @node.id }
            end

            def planned? = @row["status"] == "planned"

            def pick_command = "ledger piece PATH #{@node.id} --status planned"

            def pick_note(point)
                back = point ? " Return to #{point} when it is done." : ""
                "Pick up #{@node.id}: its trigger fired.#{back}"
            end

            def point_link(point)
                point && @tree[point] && @ids[:text].link(point)
            end
        end
    end
end
