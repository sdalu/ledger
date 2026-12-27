# frozen_string_literal: true

require_relative "browser_fixture"
require_relative "diff_fixture"
require_relative "ledger_commands"
require_relative "threads_answers_fixture"

# A ledger for test/browser/attachments.cjs: the threads fixture with its
# asks (ThreadsAnswersFixture) and, on top of it, what an item can carry:
#
#   P2   an SVG before and after            2 pictures
#   P6   a text before (it is verified)     a figure
#   O1   an HTML page                       a page
#   P13  an SVG before and a staged diff    a picture, a diff
#
# Every other item carries nothing. U1 sits under P2 and U4 under O1, so
# the Answers view groups two asks under items that carry something.
# Made by bin/ledger's words in the caller's journal.
module AttachmentsFixture
    MOCKUPS = BrowserFixture::MOCKUPS
    PIECE = ["--title", "show the diff", "--route", "sonnet, effort: low",
             "--status", "verified", "--verified-by", "me",
             "--evidence", "suite green",
             "--problem", "the fix is not committed",
             "--risk", "2/10 — the fix waits",
             "--no-picture", "the diff says it", "--awaits", "commit",
             "--scope", "commit = fix the order in a.txt"].freeze

    def self.build(journal, address)
        ThreadsAnswersFixture.build(journal, address)
        DiffFixture.stage(File.dirname(address, 2))
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        journal.transaction { placed(run) }
    end

    def self.placed(run)
        %w[before after].each do |role|
            run.call("mockup", File.join(MOCKUPS, "reorder-#{role}.svg"),
                     "--piece", "P2", "--#{role}")
        end
        run.call("mockup", File.join(MOCKUPS, "text-before.txt"),
                 "--piece", "P6", "--before")
        run.call("mockup", File.join(MOCKUPS, "page.html"),
                 "--question", "O1")
        diffed(run)
    end

    # P13: a picture and the staged diff.
    def self.diffed(run)
        run.call("piece", "new", *PIECE)
        run.call("mockup", File.join(MOCKUPS, "option-a.svg"),
                 "--piece", "P13", "--before")
        run.call("piece", "P13", "--diff")
    end
end
