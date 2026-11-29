# frozen_string_literal: true

require_relative "browser_fixture"
require_relative "ledger_commands"

# A ledger for test/browser/pairs.cjs: P1 awaits a commit with a text
# before and after (each longer than a figure), O1 with an HTML mockup.
# Made by bin/ledger's words in the caller's journal, in one transaction.
module PairsFixture
    MOCKUPS = BrowserFixture::MOCKUPS
    GOAL = ["--goal", "text pictures read in full", "--title",
            "Text pictures", "--short", "text pictures",
            "--date", "2026-11-29"].freeze
    PIECE = ["--route", "sonnet, effort: low", "--title",
             "fix the reorder", "--problem", "the fix is not committed",
             "--risk", "2/10 — the fix waits",
             "--plan", "commit it", "--status", "verified",
             "--verified-by", "me", "--evidence", "suite green"].freeze
    QUESTION = ["which layout?", "--title", "Layout choice",
                "--problem", "two layouts are on the table",
                "--risk", "3/10 — a redraw",
                "--choices", "A = the page as drawn; slow | B = a grid; slow",
                "--recommend", "A, it reads best",
                "--pending", "P1"].freeze

    def self.build(journal, address)
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        journal.transaction do
            run.call("new", *GOAL)
            run.call("piece", "new", *PIECE)
            run.call("ask", *QUESTION)
            pictures(run)
        end
    end

    def self.pictures(run)
        run.call("mockup", File.join(MOCKUPS, "page.html"),
                 "--question", "O1")
        %w[before after].each do |role|
            run.call("mockup", File.join(MOCKUPS, "text-#{role}.txt"),
                     "--piece", "P1", "--#{role}")
        end
        run.call("piece", "P1", "--awaits", "commit, push")
    end
end
