# frozen_string_literal: true

module LedgerViewer
    module Render
        # The pieces owed the user's word, and the piece building
        # questions (piece --builds): while one of them is open, the
        # piece is drawn on that question's card, on each open one's when
        # it builds several, not on its own, so it is not owed a word of
        # its own. Mixed into Reading.
        module Building
            # The pieces that cannot move without the user's word.
            def owed
                pieces.reject { it["awaits"].empty? || building?(it) }
            end

            # The piece building the open question ID, or nil.
            def builder(id)
                return unless open_question?(id)

                pieces.find { built(it).include?(id) }
            end

            # The ids of the open questions PIECE builds.
            def open_built(piece) = built(piece).select { open_question?(it) }

            private

            def built(piece) = piece["builds"].map { it["question"] }
            def building?(piece) = open_built(piece).any?

            def open_question?(id) = questions.any? { it["id"] == id }
        end
    end
end
