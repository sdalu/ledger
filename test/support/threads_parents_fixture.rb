# frozen_string_literal: true

require_relative "ledger_commands"
require_relative "threads_fixture"

# The threads fixture's ledger with parents on it: under the second goal
# (live, with a next step) a piece with a return point, a piece under it,
# a piece under that (three levels below the goal), a noticed line under
# the first piece and a piece moved under the second one; the items the
# base fixture holds stay unparented, under the first goal. What the
# parents of test/threads_tree_test.rb and test/browser/threads_parents.cjs
# read, on a ledger of its own so that the counts of threads.cjs stay as
# they are.
module ThreadsParentsFixture
    ROUTE = ThreadsFixture::ROUTE

    # id => its place: the order the items are made in.
    ITEMS = {
        "P13" => ["wire the stylesheet", "G2", "write the rules",
                  "back at the tidy goal"],
        "P14" => ["check the rules", "P13", "run the browsers",
                  "P13, once the rules are in"],
        "P15" => ["count the contrast", "P14", "measure each chip", nil]
    }.freeze

    def self.build(journal, address)
        ThreadsFixture.build(journal, address)
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        journal.transaction { items(run) }
    end

    def self.items(run)
        run.call("goal", "G2", "--next", "keep the viewer tidy")
        ITEMS.each_value do |(title, parent, step, back)|
            run.call("piece", "new", "--route", ROUTE, "--title", title,
                     "--parent", parent, "--next", step,
                     *(["--return", back] if back))
        end
        run.call("noticed", "an old rule may be unused", "--parent", "P13",
                 "--next", "search the sheets for it")
        # moved twice: the second is a re-parent
        run.call("piece", "P9", "--parent", "P14")
        run.call("piece", "P9", "--parent", "P13")
    end
end
