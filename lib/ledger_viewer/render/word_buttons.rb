# frozen_string_literal: true

require "ledger/text/step_risk"

require_relative "helpers"
require_relative "terms"

module LedgerViewer
    module Render
        # The buttons a piece offers for its word: the combined one first
        # when it awaits more than one, then one per word. Merge, push and
        # deploy follow a commit, so while the piece still awaits it only
        # the combined button and Commit give them. Each button weighed
        # by the step risk table carries its meter, 'step N/10'; the
        # combined one the highest of its words, and lists the scope of
        # every word it gives ('no scope stated' for one with none). A
        # piece marked irreversible carries the chip beside each button.
        class WordButtons
            LATER = %w[merge push deploy].freeze
            NO_SCOPE = "no scope stated"

            def initialize(scope)
                @scope = scope
            end

            def of(piece)
                id = piece["id"]
                @irreversible = piece["irreversible"] == true
                names = piece["awaits"].map { it["word"] }
                lines = piece["scope"].to_h { [it["word"], it["text"]] }
                lead(id, names, lines) + singles(names).map do |word|
                    choice(id, [word], single(word), line: lines[word])
                end
            end

            private

            def lead(id, names, lines)
                names.length > 1 ? [combined(id, names, lines)] : []
            end

            def singles(names)
                return names unless names.include?("commit")

                names - LATER
            end

            def combined(id, names, lines)
                labels = names.map { Terms::WORD_LABEL.fetch(it) }
                inner = @scope.icon("list-checks") + labels.join(" + ")
                scopes = names.zip(labels).map do |word, label|
                    [label, scope_of(lines[word])]
                end
                choice(id, names, inner, scopes:)
            end

            # What the word's scope says, else that it says nothing.
            def scope_of(text)
                text = text.to_s.strip
                text.empty? ? NO_SCOPE : text
            end

            def single(word)
                @scope.icon(Terms::WORD_ICON.fetch(word)) +
                    Terms::WORD_LABEL.fetch(word)
            end

            def choice(id, words, inner, line: nil, scopes: [])
                said = words.join("-").tr(" ", "-")
                @scope.partial(
                    "ledger/word_choice",
                    locals(words, inner, line.to_s, scopes)
                        .merge(wid: "what-#{id}-#{said}")
                )
            end

            def locals(words, inner, line, scopes)
                { cls: "word-choice#{" is-combined" unless scopes.empty?}",
                  value: words.join(", "), inner:, line:, scopes:,
                  step: step(words), irreversible: @irreversible,
                  described: !(line.empty? && scopes.empty?) }
            end

            # The meter of WORDS' step risk, '' when none is weighed.
            def step(words)
                rating = Ledger::Text::StepRisk.max(
                    words, irreversible: @irreversible
                ) or return ""

                meter = @scope.partial("ledger/rating", rating:,
                                                        label: "step")
                %(<span class="step #{Helpers.risk_band(rating)}">) +
                    "#{meter}</span>"
            end
        end
    end
end
