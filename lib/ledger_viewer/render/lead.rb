# frozen_string_literal: true

module LedgerViewer
    module Render
        # What opens a piece's card under its head, before the facets and
        # the Technical scope fold: its Context paragraph, then a Serves
        # line spelling out, one line each, the criteria it serves (the
        # code and the criterion's text) and the question whose answer
        # led to it, then a line for each series word of the user's still
        # waiting that names the piece. "" for a piece with none of these.
        class Lead
            def initialize(scope, reading)
                @scope = scope
                @reading = reading
            end

            def piece(piece)
                "#{context(piece)}#{serves(piece)}#{series(piece)}"
            end

            private

            # `Series word: commit P4 P5, push — waiting for P4`.
            def series(piece)
                piece["series"].to_a.map do |line|
                    text = line.delete_prefix("series word: ")
                    %(<p class="context"><span class="lead-label">Series ) \
                        "word:</span> #{@scope.inline(text)}</p>"
                end.join
            end

            def context(piece)
                text = piece["context"].to_s.strip
                return "" if text.empty?

                %(<p class="context"><span class="lead-label">Context:) \
                    "</span> #{@scope.inline(text)}</p>"
            end

            def serves(piece)
                lines = piece["for"].filter_map { criterion(it) } +
                        [chosen(piece["chosen_in"])].compact
                return "" if lines.empty?

                items = lines.map { %(<span class="serve">#{it}</span>) }.join
                %(<div class="serves"><span class="lead-label">Serves) \
                    "</span><span class=\"serve-list\">#{items}</span></div>"
            end

            def criterion(id)
                found = @reading.criteria.find { it["id"] == id }
                text = found ? found["text"].to_s : ""
                "#{@scope.code(id)} #{@scope.inline(text)}".strip
            end

            # "chosen in O3: the question", the code leading to the
            # question.
            def chosen(chosen)
                return unless chosen

                "chosen in #{@scope.code(chosen["question"])}: " \
                    "#{@scope.inline(chosen["title"].to_s)}"
            end
        end
    end
end
