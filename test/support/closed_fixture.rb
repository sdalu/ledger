# frozen_string_literal: true

require_relative "ledger_commands"

# A ledger closed unfinished, for test/browser/closed.cjs, which reads
# its read-only page: a decision, a question open and a piece planned
# when `close --abandon` drops them, so the record holds a dropped
# piece with its links page. Made by bin/ledger's words in the caller's
# journal.
module ClosedFixture
    GOAL = ["--goal", "a page for what is closed",
            "--title", "Closed page", "--short", "read-only",
            "--date", "2026-11-19"].freeze

    QUESTION = ["which name?", "--title", "Name choice",
                "--problem", "two names", "--risk", "2/10 — a rename",
                "--choices", "A = the short name | B = the long name",
                "--recommend", "A, it is shorter",
                "--no-picture", "a choice of words"].freeze

    def self.build(journal, address)
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        run.call("new", *GOAL)
        run.call("ask", *QUESTION)
        run.call("piece", "new", "--route", "sonnet, effort: low",
                 "--title", "rename the page", "--for", "D1")
        run.call("decide", "keep the old name — it works", "--by", "user",
                 "--date", "2026-11-19")
        run.call("close", "--abandon")
    end
end
