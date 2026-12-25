# frozen_string_literal: true

module Ledger
    module Render
        class Json
            # What a piece names beside itself: `builds`, the questions it
            # builds (piece --builds), by id, each with the decision that
            # answered it and that decision's text, both null while it is
            # open; `chosen_in`, the question whose answer led to the
            # piece (the first one it builds that is answered, else the
            # one a decision with a led_to edge to it answered) with its
            # title; and `obsoleted_by`, the piece
            # that replaces it.
            class Builds
                def initialize(snapshot)
                    @questions = by_id(snapshot.questions)
                    @pieces = by_id(snapshot.pieces)
                    @decisions = by_id(snapshot.decisions)
                    @built = built_by(snapshot.questions)
                    @answers = edges(snapshot.links) { answer?(it) }
                    @led = edges(snapshot.links) { led?(it) }
                    @answered_by = by_decision(@answers)
                end

                def call(piece)
                    by = piece[:obsoleted_by_id]
                    { builds: built(piece).map { builds(it[:id]) },
                      chosen_in: chosen_in(piece),
                      obsoleted_by: by && "P#{@pieces.fetch(by)[:n]}" }
                end

                private

                def by_id(rows) = rows.to_h { [it[:id], it] }

                # {piece row id => [the questions it builds, in order]}.
                def built_by(questions)
                    questions.select { it[:built_by_id] }.sort_by { it[:n] }
                             .group_by { it[:built_by_id] }
                end

                # {to_row => from_row} of the LINKS the block selects.
                def edges(links, &)
                    links.select(&).to_h { [it[:to_row], it[:from_row]] }
                end

                # {decision row => the first question it answered}.
                def by_decision(answers)
                    answers.each_with_object({}) do |(question, decision), out|
                        out[decision] ||= question
                    end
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
                    built = built(piece).find { @answers.key?(it[:id]) }
                    id = built&.fetch(:id) ||
                         @answered_by[@led[piece[:id]]] or return

                    question = @questions.fetch(id)
                    decision = @decisions.fetch(@answers.fetch(id))
                    { question: "O#{question[:n]}", title: question[:title],
                      decision: "X#{decision[:n]}" }
                end

                # The questions PIECE builds, in order.
                def built(piece) = @built.fetch(piece[:id], [])

                def builds(id)
                    decision = @decisions[@answers[id]]
                    { question: "O#{@questions.fetch(id)[:n]}",
                      decision: decision && "X#{decision[:n]}",
                      text: decision&.fetch(:body) }
                end
            end
        end
    end
end
