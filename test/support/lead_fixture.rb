# frozen_string_literal: true

require_relative "ledger_commands"

# A ledger of pieces that open with a context and a Serves line, for
# test/browser/lead.cjs: P1 awaits the user's word, serves two criteria
# and was chosen in the answered O1; P2 is a card in flight serving one
# criterion with a long text; P3 is verified; P4 has none of these. Made
# by bin/ledger's words in the caller's journal, in one transaction.
module LeadFixture
    GOAL = ["--goal", "pieces that say where they sit", "--title",
            "Context first", "--short", "context first",
            "--date", "2026-11-30"].freeze
    QUESTION = ["which lead?", "--title", "Lead choice",
                "--problem", "two leads are on the table",
                "--risk", "3/10 — a rewrite",
                "--choices", "A = context first; slow | B = scope first; slow",
                "--recommend", "A, plain words",
                "--no-picture", "a choice of words"].freeze
    ANSWER = "\"A = context first\" — plain words"
    ROUTE = ["--route", "sonnet, effort: low"].freeze
    CONTEXT = "On the ledger page, a piece card opens with its technical " \
              "scope, which a reader who was not there cannot follow."
    LONG = "the card tells where it sits, what is seen today and why, in " \
           "words that wrap on a narrow screen without any sideways scroll " \
           "or a horizontal cut of the line"
    ASK = ["--awaits", "start", "--problem", "waits for a go",
           "--risk", "4/10 — a wrong lead", "--no-picture",
           "no screen"].freeze

    def self.build(journal, address)
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        journal.transaction do
            start(run)
            pieces(run)
            run.call("answer", "O1", "--decision", ANSWER)
        end
    end

    def self.start(run)
        run.call("new", *GOAL)
        run.call("criterion", "new", "--text", LONG)
        run.call("criterion", "new", "--text", "the page stays short")
        run.call("ask", *QUESTION)
    end

    def self.pieces(run)
        run.call("piece", "new", *ROUTE, *ASK, "--title", "Lead with context",
                 "--what", "the card opens with its context", "--context",
                 CONTEXT, "--for", "D2,D3", "--builds", "O1")
        run.call("piece", "new", *ROUTE, "--title", "Say what it serves",
                 "--what", "one line per criterion", "--problem", "open",
                 "--context", CONTEXT, "--for", "D2")
        settled(run)
    end

    def self.settled(run)
        run.call("piece", "new", *ROUTE, "--title", "Rename the fold",
                 "--status", "verified", "--verified-by", "me",
                 "--evidence", "it reads", "--context", CONTEXT,
                 "--for", "D3")
        run.call("piece", "new", *ROUTE, "--title", "Plain piece",
                 "--what", "nothing tied")
    end
end
