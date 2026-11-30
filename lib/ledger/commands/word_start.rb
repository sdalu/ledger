# frozen_string_literal: true

require "ledger/text/awaits"

module Ledger
    module Commands
        # The start of a piece that builds a question (piece --builds):
        # refused while that question is open, since the start would act
        # before the answer the piece is built from. Mixed into Word.
        module WordStart
            private

            def built!(piece, given)
                return unless start?(given)

                open = journal.db[:questions]
                              .where(built_by_id: piece[:id], closed_at: nil)
                              .order(:n).select_map(:n)
                return if open.empty?

                refs = open.map { "O#{it}" }.join(", ")
                refuse("P#{piece[:n]} builds #{refs}: answer #{refs} first")
            end

            def start?(given)
                Text::Awaits.split(given).map(&:strip).include?("start")
            end
        end
    end
end
