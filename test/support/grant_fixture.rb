# frozen_string_literal: true

require_relative "ledger_commands"
require_relative "threads_fixture"

# The threads fixture's ledger holding a standing grant (`allow`), which
# the ledger's page shows in its band with a Revoke (test/grant_band_test.rb,
# test/browser/grant.cjs). The browser check files and takes it back with
# bin/ledger.
module GrantFixture
    ACTIONS = "commit,push,merge"
    LAST_DAY = "2999-12-31"

    def self.build(journal, address)
        ThreadsFixture.build(journal, address)
        LedgerCommands.run(journal, "allow", address, ACTIONS, "--until",
                           LAST_DAY)
    end
end
