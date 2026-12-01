# frozen_string_literal: true

require_relative "ledger_commands"

# A ledger for test/browser/recommend.cjs: one open question recommending
# A, whose recommendation the script moves to B with `ask O1
# --recommend ... --reason ...`. Made by bin/ledger's words in the
# caller's journal, in one transaction.
module RecommendFixture
    GOAL = ["--goal", "a recommendation that says it moved", "--title",
            "Moved pick", "--short", "moved pick",
            "--date", "2026-11-30"].freeze
    QUESTION = ["which probe?", "--title", "Probe choice",
                "--problem", "the probe reads a file that is gone",
                "--risk", "3/10 — a wrong probe",
                "--choices", "A = rxinfo; slow | B = diag; fast",
                "--recommend", "A, it is the usual probe",
                "--no-picture", "a choice of words"].freeze

    def self.build(journal, address)
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        journal.transaction do
            run.call("new", *GOAL)
            run.call("ask", *QUESTION)
        end
    end
end
