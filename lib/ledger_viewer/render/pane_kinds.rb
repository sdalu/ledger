# frozen_string_literal: true

require_relative "builds_line"
require_relative "commit_diff"
require_relative "gates"
require_relative "pane_answered"
require_relative "pane_folds"
require_relative "text"

module LedgerViewer
    module Render
        # What is particular to each kind of item in its pane (ThreadsPane):
        # `lead`, what the user can do about it, drawn first; `sections`,
        # its case; and the facts a part is missing, which the pane names
        # in one closing line rather than as empty headings.
        module PaneKinds
            include PaneFolds

            private

            # What comes first: the user's turn, if it is theirs.
            def lead
                case @node.kind
                when :piece then piece_lead
                when :question then question_lead
                when :noticed then @forms.noticed
                else ""
                end
            end

            # What follows the case: an ask's mark read comes after its
            # answer and its words.
            def after = @node.kind == :ask ? @forms.read(@row) : ""

            # The answer form of an open question, the choice made of an
            # answered one.
            def question_lead
                return @forms.answer(@row, open: true) if open_question?

                PaneAnswered.new(@views, @scope, @reading, ids(@node))
                            .html(@row)
            end

            def piece_lead
                return @forms.pickup if trigger_fired?
                return "" if %i[done dropped].include?(@node.state)

                @forms.words(@row)
            end

            def trigger_fired?
                @tree.trigger_of(@node.id)&.fetch(:state) == "fired"
            end

            def open_question?
                @reading.questions.any? { it["id"] == @node.id }
            end

            def sections
                found = case @node.kind
                        when :goal then goal_parts
                        when :piece then piece_parts
                        when :question then question_parts
                        when :ask then ask_parts
                        else [["line", "The line", @row["line"].to_s]]
                        end
                found.filter_map { part(*it) } + change
            end

            # What a piece out or awaiting a commit holds to read: the
            # staged diff and the gates, as the old cards drew them.
            def change
                return [] unless @node.kind == :piece

                scope = @scope.page
                html = CommitDiff.new(scope, @reading.place).html(@row) +
                       Gates.new(scope).html(@row)
                html.empty? ? [] : [Section.new("change", "The change", html)]
            end

            def goal_parts
                [["quote", "Quote", @row["quote"]],
                 ["context", "Context", @row["context"]]]
            end

            def piece_parts
                [["context", "Context", @row["context"]],
                 ["plan", "Plan", @row["plan"] || @row["brief"]],
                 ["problem", "Problem", @row["problem"]],
                 ["risk", "Risk", risk(@row["risk"])],
                 ["done_when", "Done when", @row["done_when"]],
                 ["evidence", "Evidence", evidence],
                 ["kept", "Why it is kept", @row["kept_reason"]]]
            end

            # What a piece shows as evidence, then a line for the questions
            # it builds (piece --builds).
            def evidence
                built = BuildsLine.text(@reading, @row)
                [@row["evidence"].to_s, ("Builds #{built}" unless built.empty?)]
                    .compact.reject(&:empty?).join("\n")
            end

            def question_parts
                [["case", "The case", @row["detail"]],
                 ["problem", "Problem", @row["problem"]],
                 ["risk", "Risk", risk(@row["risk"])]]
            end

            def ask_parts
                [["answer", "The answer",
                  @row["answer"] || "The session has not answered yet."],
                 ["quote", "Your words", @row["quote"]]]
            end

            def risk(held) = held && held["text"]

            def part(key, title, text)
                if text.to_s.strip.empty?
                    @empties << title.downcase if skippable?(key)
                    return
                end
                Section.new(key, title,
                            %(<p class="thr-prose">#{@text.html(text)}</p>))
            end

            # An ask without an answer says so in its own words.
            def skippable?(key) = !(@node.kind == :ask && key == "answer")
        end
    end
end
