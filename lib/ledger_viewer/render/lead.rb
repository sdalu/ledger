# frozen_string_literal: true

require_relative "id_chip"

module LedgerViewer
    module Render
        # What opens a piece's card under its head, before the facets and
        # the Technical scope fold: its Context paragraph, then a Serves
        # line spelling out, one line each, the criteria it serves (the
        # id chip and the criterion's text) and the question whose answer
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
                "#{chip(id, "#crit-#{id}")} #{@scope.inline(text)}".strip
            end

            # "chosen in O3: the question", the chip leading to the
            # question while it is open, else to the decision's row.
            def chosen(chosen)
                return unless chosen

                id = chosen["question"]
                "chosen in #{chip(id, href(chosen))}: " \
                    "#{@scope.inline(chosen["title"].to_s)}"
            end

            def href(chosen)
                id = chosen["question"]
                return "#q-#{id}" if @reading.questions.any? { it["id"] == id }

                at = @reading.decision_ids.index(chosen["decision"])
                at ? "#dec-#{at}" : "#q-#{id}"
            end

            def chip(id, href) = IdChip.link(@scope, id, href, "")
        end
    end
end
