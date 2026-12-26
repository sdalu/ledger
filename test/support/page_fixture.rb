# frozen_string_literal: true

require_relative "asks_fixture"
require_relative "ledger_commands"
require_relative "threads_parents_fixture"

# The ledger of test/browser/page_*.cjs: the parents fixture's ledger
# (three levels of pieces under the second goal, a noticed line under the
# first), the user's asks (AsksFixture), a piece awaiting a push (the word
# that asks to be confirmed), two more questions to answer and a piece
# parked on a trigger that has fired, so that the page's pane has one of
# each kind of item and each action to try. Made by bin/ledger's words in
# the caller's journal.
module PageFixture
    ROUTE = ThreadsFixture::ROUTE

    # Two more questions to answer, one for each narrow width of the
    # browser checks (the first, O1, is the fixture's own).
    QUESTIONS = [
        ["which pane first?", "--title", "First pane",
         "--problem", "the pane opens on one thing", "--risk",
         "2/10 — a click", "--choices",
         "A = the case; none | B = the facts; none",
         "--recommend", "A, the case", "--no-picture", "words"],
        ["which sheet height?", "--title", "Sheet height",
         "--problem", "the sheet opens at one height", "--risk",
         "2/10 — a click", "--choices", "A = half; none | B = full; none",
         "--recommend", "A, half", "--no-picture", "words"]
    ].freeze

    # P16, verified and awaiting its push.
    PUSH = ["new", "--route", ROUTE, "--title", "publish the page",
            "--status", "verified", "--verified-by", "me",
            "--evidence", "suite green", "--problem", "the commits go public",
            "--risk", "5/10 — a push stays public", "--plan", "push main",
            "--no-picture", "a push", "--awaits", "push"].freeze

    # P17, parked until P1 is verified, which it is made so just after.
    PARKED = ["new", "--route", ROUTE, "--title", "pick the tree back up",
              "--status", "deferred", "--until", "the first piece is " \
                                                 "verified",
              "--trigger", "state P1 verified"].freeze

    def self.build(journal, address)
        ThreadsParentsFixture.build(journal, address)
        AsksFixture.build(journal, address)
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        journal.transaction { items(run) }
    end

    def self.items(run)
        run.call("piece", *PUSH)
        run.call("piece", *PARKED)
        QUESTIONS.each { run.call("ask", *it) }
        run.call("piece", "P1", "--status", "verified", "--verified-by",
                 "me", "--evidence", "the module is in")
    end
end
