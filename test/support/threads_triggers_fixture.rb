# frozen_string_literal: true

require_relative "ledger_commands"
require_relative "threads_fixture"

# The threads fixture's ledger with a trigger that has fired: a new piece
# parked on `state P1 verified`, whose watched piece is then verified.
# The deferred piece P3 of the base fixture keeps no trigger: the browser
# check arms it live. What test/browser/threads_triggers.cjs and the
# trigger tests of the page read, on a ledger of its own so that the
# counts of threads.cjs stay as they are.
module ThreadsTriggersFixture
    ROUTE = ThreadsFixture::ROUTE

    # The piece that waits, its words and the trigger it carries.
    WAITING = ["--title", "wire the outline in",
               "--status", "deferred", "--until", "the tree module is done",
               "--trigger", "state P1 verified"].freeze

    def self.build(journal, address)
        ThreadsFixture.build(journal, address)
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        journal.transaction do
            run.call("piece", "new", "--route", ROUTE, *WAITING)
            run.call("piece", "P1", "--status", "verified", "--verified-by",
                     "me", "--evidence", "the module is in")
        end
    end
end
