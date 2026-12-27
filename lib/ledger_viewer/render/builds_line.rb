# frozen_string_literal: true

module LedgerViewer
    module Render
        # What a piece builds (piece --builds), as the Record tab's Builds
        # fold and a piece's pane (a line of its evidence) say it: each
        # question it builds, open or answered.
        module BuildsLine
            module_function

            # [[question id, "open" | "answered"]] of `piece`, read as
            # `reading`; none for a piece that builds nothing.
            def of(reading, piece)
                open = reading.open_built(piece)
                piece["builds"].map do |built|
                    id = built["question"]
                    [id, open.include?(id) ? "open" : "answered"]
                end
            end

            # "O1 open, O2 answered", "" when the piece builds nothing.
            def text(reading, piece)
                of(reading, piece).map { it.join(" ") }.join(", ")
            end
        end
    end
end
