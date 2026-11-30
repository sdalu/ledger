# frozen_string_literal: true

module LedgerViewer
    module Render
        # What the parts of one ledger page are built from: the page's
        # scope, the reading of the ledger, and the builders that draw
        # its forms, cases, references, pictures and Markdown, the fold
        # that asks for a picture, and the RAID line of each piece and
        # question, the ties of each piece, and the lead (Lead) that opens
        # its card.
        Kit = Data.define(:scope, :reading, :lid, :say, :word, :picture,
                          :cases, :refs, :mockups, :blocks, :raid, :ties,
                          :lead) do
            # What the cards read beside a piece: its RAID line, its ties
            # and its lead (context, what it serves).
            def self.readers(scope, reading)
                { raid: Raid.new(scope, reading),
                  ties: Ties.new(scope, reading),
                  lead: Lead.new(scope, reading) }
            end
        end
    end
end
