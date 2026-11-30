# frozen_string_literal: true

module Ledger
    module Render
        class Json
            # What a piece names beside itself: `builds`, the question it
            # builds (piece --builds) with the decision that answered it
            # and that decision's text, both null while it is open;
            # `chosen_in`, the question whose answer led to the piece (the
            # one it builds, else the one a decision with a led_to edge to
            # it answered) with its title; and `obsoleted_by`, the piece
            # that replaces it.
            class Builds
                def initialize(snapshot)
                    @questions = snapshot.questions.to_h { [it[:id], it] }
                    @pieces = snapshot.pieces.to_h { [it[:id], it[:n]] }
                    @decisions = snapshot.decisions.to_h { [it[:id], it] }
                    @answers = edges(snapshot.links) { answer?(it) }
                    @led = edges(snapshot.links) { led?(it) }
                end

                def call(piece)
                    by = piece[:obsoleted_by_id]
                    { builds: builds(piece[:builds_id]),
                      chosen_in: chosen_in(piece),
                      obsoleted_by: by && "P#{@pieces.fetch(by)}" }
                end

                private

                # {to_row => from_row} of the LINKS the block selects.
                def edges(links, &)
                    links.select(&).to_h { [it[:to_row], it[:from_row]] }
                end

                def answer?(link)
                    link[:kind] == "answers" && link[:to_kind] == "O"
                end

                def led?(link)
                    link[:kind] == "led_to" && link[:from_kind] == "X" &&
                        link[:to_kind] == "P"
                end

                # {question: "O3", title:, decision: "X5"} of the question
                # whose answer led to PIECE; nil when none did (a question
                # still open led nowhere).
                def chosen_in(piece)
                    built = piece[:builds_id]
                    id = (built if @answers.key?(built)) ||
                         @answers.key(@led[piece[:id]]) or return

                    question = @questions.fetch(id)
                    decision = @decisions.fetch(@answers.fetch(id))
                    { question: "O#{question[:n]}", title: question[:title],
                      decision: "X#{decision[:n]}" }
                end

                def builds(id)
                    return unless id

                    decision = @decisions[@answers[id]]
                    { question: "O#{@questions.fetch(id)[:n]}",
                      decision: decision && "X#{decision[:n]}",
                      text: decision&.fetch(:body) }
                end
            end
        end
    end
end
