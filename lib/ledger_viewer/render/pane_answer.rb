# frozen_string_literal: true

require_relative "case"
require_relative "reading"
require_relative "terms"

module LedgerViewer
    module Render
        # What the answer form of a question's pane draws: each option with
        # its meaning, its picture and the box for a comment on it, or, for
        # a question answered per item, each item with the options to pick
        # from and the box for a comment on it. An option whose text says
        # `in your comment` is not sent without that comment (the server
        # holds it too, SayAnswer).
        class PaneAnswer
            NEEDS = "in your comment"

            # `mockups`: the Mockups that draw the question's pictures;
            # `reading`: the ledger's Reading; `scope`: what draws a line.
            def initialize(mockups, reading, scope)
                @mockups = mockups
                @reading = reading
                @scope = scope
            end

            # The line that says the recommendation moved, with the pick
            # it replaced and why; "" while it never moved.
            def moved(question) = Case.new(@scope).moved(question)

            # The id of the piece that this answer starts too (piece
            # --builds), or "": the piece builds the question and no other
            # question it builds is still open.
            def starts(question)
                piece = @reading.builder(question["id"]) or return ""

                open = @reading.open_built(piece) == [question["id"]]
                open ? piece["id"] : ""
            end

            # The options, each {value, label, effect, cost, shot,
            # recommended, note}; `note` is the comment box's {key, needs}.
            def choices(question)
                recommended = question["recommend"].to_s
                shots = @mockups.shots(question)
                question["choices"].map do |choice|
                    option(choice, shots.fetch(choice["text"], ""),
                           recommended.start_with?(choice["label"]))
                end
            end

            # The items of a question answered per item, each {item,
            # options, note}; none for a question answered as a whole.
            def items(question)
                return [] if question["choices"].empty?

                options = Reading.options(question)
                question["items"].map do |item|
                    { item:, note: { key: item, needs: false },
                      options: options.map do |text|
                          { value: text, code: Terms.option_code(text) }
                      end }
                end
            end

            private

            # One option, with its picture `shot` and whether it is the
            # recommended one.
            def option(choice, shot, recommended)
                text = choice["text"]
                { value: text, label: choice["label"],
                  effect: choice["effect"].to_s, cost: choice["cost"].to_s,
                  shot:, recommended:,
                  note: { key: text, needs: text.include?(NEEDS) } }
            end
        end
    end
end
