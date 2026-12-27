# frozen_string_literal: true

require_relative "ledger_commands"
require_relative "threads_fixture"
require_relative "threads_parents_fixture"

# The parents fixture's ledger with its chain made longer: under the
# second goal P13, P14 and P15 as there, then P16, P17 and P18 each
# under the one before, so P18 stands six levels below its goal. What
# test/browser/threads_map_root.cjs reads: the path from that goal to
# P18 laid on one row, its root kept in view in the Map's box.
module ThreadsDeepFixture
    ROUTE = ThreadsFixture::ROUTE

    # id => [title, parent]: the order the items are made in.
    ITEMS = {
        "P16" => ["list the chips", "P15"],
        "P17" => ["pick a colour", "P16"],
        "P18" => ["check the pair", "P17"]
    }.freeze

    def self.build(journal, address)
        ThreadsParentsFixture.build(journal, address)
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        journal.transaction do
            ITEMS.each_value do |(title, parent)|
                run.call("piece", "new", "--route", ROUTE, "--title", title,
                         "--parent", parent, "--next", "go on")
            end
        end
    end
end
