# frozen_string_literal: true

require_relative "ledger_commands"

# The user's asks on the threads fixture's ledger (test/support/
# threads_fixture.rb), one for each thing the Answers view tells apart,
# made by `user-ask` in the caller's journal and filed in this order:
#
#   U1 under P2 (live)     answered, unread
#   U2 under P6 (done)     answered, read (a read entry, taken)
#   U3 under P6 (done)     answered, unread: settled by its thread
#   U4 under O1 (waiting)  asked, no answer yet
#   U5 under G2 (live)     answered, unread, replaced by U7: settled
#   U6 under no item       answered, unread
#   U7 under G2            asked
module AsksFixture
    ASKS = [
        ["How do the tabs work?", "how do the tabs work and why", "P2"],
        ["Which key goes back?", "which key goes back to where I am", "P6"],
        ["Is the map readable?", "is the map readable on a phone", "P6"],
        ["Which tab opens first?", "which tab should open first", "O1"],
        ["Show the old layout", "show me the old layout again", "G2"],
        ["Keep the page offline?", "can the page work offline", nil],
        ["The old layout, shorter", "the old layout, but shorter", "G2"]
    ].freeze

    ANSWERS = { 1 => "Tabs switch views.", 2 => "The h key.\nIt returns.",
                3 => "Yes, scrolling on its own.", 5 => "Here is the old one.",
                6 => "No: it needs the viewer." }.freeze

    def self.build(journal, address)
        run = lambda do |*args|
            LedgerCommands.run(journal, "user-ask", address, *args)
        end
        ASKS.each do |title, quote, under|
            run.call(title, "--quote", quote, *(["--under", under] if under))
        end
        ANSWERS.each { |n, text| run.call("U#{n}", "--answer", text) }
        read(journal, address, run, "U2")
        run.call("U5", "--by", "U7")
    end

    # The viewer's mark read on `ask`, then the session filing it.
    def self.read(journal, address, run, ask)
        id = Ledger::Inbox.append(
            journal, address, [{ "ref" => ask, "read" => true, "text" => "" }],
            actor: "viewer:anna"
        ).first
        run.call(ask, "--read", "--take", id)
    end
end
