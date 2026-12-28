# frozen_string_literal: true

require_relative "asks_fixture"
require_relative "ledger_commands"
require_relative "threads_parents_fixture"

# A ledger for test/browser/item_codes.cjs: the parents fixture's tree (P13
# > P14 > P15 under G2, the noticed line Z3 under P13), the threads
# fixture's items in every state, the user's asks, and what the Record
# holds: a fact (F1), a constraint (C1), a criterion marked, not met (D1) and a
# decision (X2) whose words name F1, C1 and D1, so that each is a code
# in prose. Made by bin/ledger's words in the caller's journal.
module ItemCodesFixture
    FACT = "the pane opens on the item — notes/panes.md:3"
    DECISION = "keep the codes as links, as F1 and C1 say, until D1 is met"

    def self.build(journal, address)
        ThreadsParentsFixture.build(journal, address)
        AsksFixture.build(journal, address)
        journal.transaction { record(journal, address) }
    end

    def self.record(journal, address)
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        run.call("fact", FACT)
        run.call("constraint", "keep it small", "--where", "a turn",
                 "--said-in", "fixture")
        run.call("criterion", "D1", "--unmet", "not seen yet")
        run.call("decide", DECISION, "--by", "me")
    end
end
