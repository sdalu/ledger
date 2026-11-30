# frozen_string_literal: true

module LedgerViewer
    module Render
        # The part of a question's card that a piece building it adds
        # (piece --builds): under the picker, the piece's title, its
        # plan, its risk and its pictures, so one card asks the answer
        # and the start together, its one button sending both.
        class BuildsPart
            def initialize(kit)
                @kit = kit
                @scope = kit.scope
            end

            # SPEC (a SayForm::Spec) with the piece building its question
            # while no answer is sent; SPEC itself otherwise. A piece
            # building several open questions starts with the answer to
            # the last of them: the others' cards only say so.
            def spec(spec)
                piece = spec.replaces.empty? && @kit.reading.builder(spec.ref)
                return spec unless piece

                others = @kit.reading.open_built(piece) - [spec.ref]
                spec.with(starts: others.empty? ? piece["id"] : "",
                          built: html(piece, spec.ref, others))
            end

            private

            def html(piece, ref, others)
                id = piece["id"]
                name = piece["builds"].one? ? id : "#{id}-#{ref}"
                "<div class=\"builds-part\" id=\"builds-#{name}\">" \
                    "#{head(id, piece["title"], others)}#{facets(piece)}" \
                    "#{@kit.mockups.sides(piece)}</div>"
            end

            def head(id, title, others)
                again = once(others)
                "<p class=\"builds-head\">Then starts <a class=\"id-link\" " \
                    "href=\"#piece-#{id}\">#{@scope.chip(id)}</a> " \
                    "#{@scope.inline(title)}#{again}</p>"
            end

            # " once O2 is answered too", "" when nothing else is open.
            def once(others)
                return "" if others.empty?

                " once #{others.join(", ")} #{others.one? ? "is" : "are"} " \
                    "answered too"
            end

            def facets(piece)
                @kit.ties.piece(piece) + @kit.cases.facets(piece) +
                    @kit.raid.piece(piece)
            end
        end
    end
end
