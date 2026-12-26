# frozen_string_literal: true

require_relative "browser_fixture"
require_relative "ledger_commands"
require_relative "pairs_fixture"

# A ledger for test/browser/threads_pane_pictures.cjs: the pairs fixture
# (P1's text pair, O1's page) and P2 with an SVG before and after, and
# O1's option A with a picture of its own.
module PanePicturesFixture
    MOCKUPS = BrowserFixture::MOCKUPS

    def self.build(journal, address)
        PairsFixture.build(journal, address)
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        journal.transaction do
            run.call("piece", "new", *PairsFixture::PIECE,
                     "--title", "redraw the header")
            sides(run)
        end
    end

    def self.sides(run)
        %w[before after].each do |role|
            run.call("mockup", File.join(MOCKUPS, "reorder-#{role}.svg"),
                     "--piece", "P2", "--#{role}")
        end
        run.call("mockup", File.join(MOCKUPS, "option-a.svg"),
                 "--question", "O1", "--choice", "A")
    end
end
