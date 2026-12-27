# frozen_string_literal: true

require_relative "ledger_commands"

# A ledger for test/browser/ported.cjs, what the old page's own checks
# looked at, now on the merged page: O1 with a long title, a long unbroken
# word and three options whose recommendation moved; P1 out with gates and
# a risk rated 7; P2 after P1 (a tie) that takes a comment; P3 with a long
# title. Made by bin/ledger's words in the caller's journal.
module PortedFixture
    ROUTE = "sonnet, effort: low"
    LONG = "a title that runs on and on and on and on and on, wrapping"
    UNBROKEN = "x" * 90
    GOAL = ["--goal", "check what the old page was checked for", "--title",
            "Ported", "--short", "ported", "--date", "2026-12-27"].freeze
    ASK = ["which one?", "--title", LONG, "--problem",
           "two ways, and #{UNBROKEN} too", "--risk", "4/10 — a redo",
           "--choices",
           "A = the short way, which is fast and cheap; slow | " \
           "B = the long way, which takes all week and costs more; slow | " \
           "C = neither; slow",
           "--recommend", "A, it is shorter", "--no-picture",
           "a choice of words"].freeze

    def self.build(journal, address)
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        journal.transaction do
            run.call("new", *GOAL)
            run.call("ask", *ASK)
            run.call("ask", "O1", "--recommend", "B, A is gone",
                     "--reason", "A needs a tool that is gone")
            pieces(run)
        end
    end

    def self.pieces(run)
        piece = lambda do |title, *more|
            run.call("piece", "new", "--route", ROUTE, "--title", title,
                     "--no-picture", "internal", *more)
        end
        piece.call("write the lexer", "--risk", "7/10 — a wrong lexer")
        run.call("piece", "P1", "--status", "out", "--session", "s1")
        run.call("piece", "P1", "--gate", "rubocop: passed")
        run.call("piece", "P1", "--gate", "unit: failed (2 failures)")
        piece.call("write the parser", "--after", "P1")
        piece.call(LONG, "--plan", "plan #{UNBROKEN} done")
    end
end
