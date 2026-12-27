# frozen_string_literal: true

require_relative "ledger_commands"

# A ledger for test/browser/moved.cjs, the features the cards page handed
# to the pane, the band and the Record tab: O1 (risk 3, its option B asks
# for a comment) and O2 (risk 9) to answer; P1 (risk 2) and P2 (risk 6)
# verified and awaiting their commit word; P3 building O1; P4 out with a
# delegate the hooks saw; P5 planned, with no picture; P6 and P7 awaiting
# deploy, a second set that awaits the same word. Made by bin/ledger's
# words in the caller's journal.
module MovedFixture
    ROUTE = "sonnet, effort: low"
    GOAL = ["--goal", "hand the cards' features over", "--title",
            "Hand over", "--short", "hand over", "--date",
            "2026-12-26"].freeze
    LEXER = ["which lexer?", "--title", "Lexer choice", "--problem",
             "two lexers are on the table", "--risk", "3/10 — a rewrite",
             "--choices",
             "A = hand-written; slow | " \
             "B = generated, say why in your comment; slow",
             "--recommend", "A, fewer tools", "--no-picture",
             "a choice of words"].freeze
    SIDE = ["which side?", "--title", "Side choice", "--problem", "two sides",
            "--risk", "9/10 — wide", "--choices",
            "C = up; slow | D = down; slow", "--recommend", "C, simple",
            "--no-picture", "a choice of words"].freeze
    VERIFIED = ["--status", "verified", "--verified-by", "me", "--evidence",
                "suite green", "--problem", "the fix is not committed",
                "--no-picture", "a wording change", "--awaits",
                "commit"].freeze
    DEPLOYED = (VERIFIED[0..-2] + ["deploy"]).freeze
    BUILDING = ["--plan", "the lexer the answer picks", "--builds", "O1",
                "--awaits", "start", "--problem", "waits for a go", "--risk",
                "4/10 — a wrong lexer", "--no-picture", "no screen"].freeze

    def self.build(journal, address)
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        journal.transaction do
            run.call("new", *GOAL)
            run.call("ask", *LEXER)
            run.call("ask", *SIDE)
            pieces(run)
        end
        delegate(journal, address)
    end

    # P1 to P7, each with a title and what else it takes.
    def self.pieces(run)
        piece = lambda do |title, *more|
            run.call("piece", "new", "--route", ROUTE, "--title", title, *more)
        end
        verified(piece)
        piece.call("write the lexer", *BUILDING)
        piece.call("write the parser", "--plan", "tokens first",
                   "--no-picture", "internal")
        run.call("piece", "P4", "--status", "out", "--session", "s1")
        piece.call("squash the tokens", "--no-picture", "internal")
        deploys(piece)
    end

    # P6 and P7, verified and awaiting the same word, deploy.
    def self.deploys(piece)
        %w[docs notes].each do |what|
            piece.call("ship the #{what}", "--risk", "5/10 — docs", *DEPLOYED)
        end
    end

    # P1 and P2, verified and awaiting their commit word.
    def self.verified(piece)
        piece.call("fix the reorder", "--risk", "2/10 — small", *VERIFIED)
        piece.call("fix the cache", "--risk", "6/10 — shared", *VERIFIED)
    end

    # A delegate of P4, first called 3 minutes ago, last 1 minute ago.
    def self.delegate(journal, address)
        now = (Time.now.to_f * 1000).to_i
        rows = [["B", now - 180_000, "a1", address, "P4", "[]"],
                ["C", now - 60_000, "a1", "pre", "Edit", ""]]
        rows.each do |row|
            Ledger::Delegates.append("s1", *row, journal: journal.path)
        end
    end
end
