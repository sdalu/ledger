# frozen_string_literal: true

require_relative "ledger_commands"
require_relative "threads_fixture"

# The ledger test/browser/layout.cjs measures: the threads fixture (every
# state at least once, two goals) and forty more pieces settled under its
# first goal, so the outline holds more settled rows than a window shows,
# and one entry sent from the page about P4 that no session has filed.
module LayoutFixture
    SETTLED = 40
    SENT = [{ "ref" => "P4", "text" => "go" }].freeze

    def self.build(journal, address)
        ThreadsFixture.build(journal, address)
        journal.transaction do
            SETTLED.times { settle(journal, address, it) }
            Ledger::Inbox.append(journal, address, SENT,
                                 actor: "viewer:fixture")
        end
    end

    def self.settle(journal, address, number)
        LedgerCommands.run(journal, "piece", address, "new",
                           "--route", ThreadsFixture::ROUTE,
                           "--title", "settled piece number #{number}",
                           "--for", "D1", "--status", "verified",
                           "--verified-by", "me", "--evidence", "seen")
    end
end
