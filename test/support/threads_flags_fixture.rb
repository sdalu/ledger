# frozen_string_literal: true

require_relative "ledger_commands"
require_relative "threads_fixture"

# The threads fixture's ledger with every thread rule raised once: the
# noticed line Z1 untouched for 15 days (unopened-untouched), the second
# goal G2 holding four side goals (side-goals) and sharing its goal with a
# twin ledger at the same place (duplicate-goal), and the piece P13,
# untouched for 8 days with P14 live under it (thread-untouched). What
# test/threads_flags_test.rb and test/browser/threads_flags.cjs read, on a
# ledger of its own so that the counts of threads.cjs stay as they are.
module ThreadsFlagsFixture
    DAY = 86_400_000
    ROUTE = ThreadsFixture::ROUTE
    TWIN = "LEDGER-twin.md"
    # The item (its kind, table and filter) and the days since it was
    # last written.
    AGED = { ["Z", :noticed, {}] => 15, ["P", :pieces, { n: 13 }] => 8 }.freeze

    def self.build(journal, address)
        ThreadsFixture.build(journal, address)
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        journal.transaction do
            items(run)
            twin(journal, address)
        end
        age(journal, journal.ledger(address)[:id])
    end

    def self.items(run)
        run.call("goal", "G2", "--next", "keep the viewer tidy")
        4.times { |n| side_goal(run, n) }
        run.call("piece", "new", "--route", ROUTE, "--title", "outer thread",
                 "--next", "build it", "--status", "out", "--session", "s1")
        run.call("piece", "new", "--route", ROUTE, "--title", "inner thread",
                 "--parent", "P13")
    end

    def self.side_goal(run, number)
        run.call("goal", "--quote", "a side goal number #{number} of tidying",
                 "--title", "Side goal #{number}", "--short", "side",
                 "--parent", "G2")
    end

    # A live ledger at the same place whose goal is the second one's.
    def self.twin(journal, address)
        place = File.dirname(address)
        LedgerCommands.run(journal, "new", File.join(place, TWIN),
                           "--goal", "also keep the viewer tidy",
                           "--title", "Tidy viewer", "--short", "x",
                           "--date", "2026-12-21", "--confirmed", "yes")
    end

    # Z1 and P13 last written long ago.
    def self.age(journal, ledger_id)
        now = Time.now.to_i * 1000
        AGED.each do |(kind, table, only), days|
            row = journal.db[table].where(ledger_id:, **only).get(:id)
            journal.db[:tree].where(ledger_id:, item_kind: kind, item_id: row)
                   .update(touched_at: now - (days * DAY))
        end
    end
end
