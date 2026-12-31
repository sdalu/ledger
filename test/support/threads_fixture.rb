# frozen_string_literal: true

require_relative "browser_fixture"
require_relative "ledger_commands"

# A ledger for the threads page (test/threads_tree_test.rb, test/browser/
# threads.cjs): two goals (the first live, the second done), two
# criteria, and one item for each state the tree derives: pieces
# planned, out with a doing line, deferred, awaiting a word, blocked,
# verified, kept (awaiting, with evidence, with none), dropped and sent
# back; an open and an answered question, an open one a piece builds
# (O3, which P1 answers) and two noticed lines; the piece with a plan is
# after P1. Made by bin/ledger's words in the caller's journal, in one
# transaction.
module ThreadsFixture
    GOALS = [["--goal", "a page for the threads",
              "--title", "Threads page", "--short", "the tree of the work",
              "--date", "2026-12-20"],
             ["--quote", "also keep the viewer tidy",
              "--title", "Tidy viewer", "--short", "no stray rules",
              "--date", "2026-12-21"]].freeze

    CRITERIA = ["the outline shows the tree",
                "the focus shows one item"].freeze

    ROUTE = "sonnet, effort: low"

    PIECES = [
        ["--title", "build the tree module", "--for", "D1"],
        ["--title", "draw the outline", "--for", "D1", "--status", "out",
         "--session", "fixture-session", "--doing", "folding the rows"],
        ["--title", "draw the map later", "--for", "D2", "--status",
         "deferred", "--until", "the outline is signed off"],
        ["--title", "ask before going on", "--awaits", "other (your go)",
         "--problem", "the next step needs a go",
         "--risk", "2/10 — the step waits", "--plan", "go on"],
        ["--title", "blocked on a font", "--status", "blocked"],
        ["--title", "the verified one", "--for", "D1", "--status", "verified",
         "--verified-by", "me", "--evidence", "seen in the browser"],
        ["--title", "dropped idea", "--status", "dropped"],
        ["--title", "sent back to plan", "--status", "back"],
        ["--title", "a piece with a plan", "--plan", "write the tests first",
         "--after", "P1"]
    ].freeze

    KEPT = [
        ["--title", "kept, awaiting you", "--status", "kept: the user holds it",
         "--awaits", "other (your pick)", "--problem", "a pick is needed",
         "--risk", "2/10 — it waits", "--plan", "take the pick"],
        ["--title", "kept, with its evidence", "--status",
         "kept: the user holds it too", "--evidence", "checked by hand"],
        ["--title", "kept, still going", "--status", "kept: runs by itself"]
    ].freeze

    QUESTIONS = [
        ["which tab first?", "--title", "First tab",
         "--problem", "five tabs, one opens", "--risk", "2/10 — a click",
         "--choices", "A = outline; none | B = focus; none",
         "--recommend", "A, it is the whole tree", "--no-picture", "words"],
        ["which key?", "--title", "Return key",
         "--problem", "one key goes back", "--risk", "2/10 — a key",
         "--choices", "A = h; none | B = Home; none",
         "--recommend", "A, short", "--no-picture", "words"],
        ["which order?", "--title", "Build order",
         "--problem", "the plan has two orders", "--risk", "2/10 — a rerun",
         "--choices", "A = tree first; none | B = map first; none",
         "--recommend", "A, the tree is the base", "--no-picture", "words",
         "--by", "P1"]
    ].freeze

    NOTICED = ["the old header wraps at 300 px", "a second stray line"].freeze

    def self.build(journal, address)
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        journal.transaction do
            items(run)
            picture(run)
            run.call("answer", "O2", "--decision", "\"A = h\" — short")
            run.call("goal", "G1", "--done", "all of it kept")
            run.call("piece", "P2", "--doing", "folding the rows, then the map")
        end
    end

    # O2's option A, drawn: an answered question keeps it in its box.
    def self.picture(run)
        file = File.join(BrowserFixture::MOCKUPS, "return-key-a.svg")
        run.call("mockup", file, "--question", "O2", "--choice", "A")
    end

    def self.items(run)
        run.call("new", *GOALS.first)
        run.call("goal", *GOALS.last)
        CRITERIA.each { run.call("criterion", "new", "--text", it) }
        PIECES.each { run.call("piece", "new", "--route", ROUTE, *it) }
        KEPT.each { run.call("piece", "new", *it) }
        QUESTIONS.each { run.call("ask", *it) }
        run.call("piece", "P9", "--builds", "O3")
        NOTICED.each { run.call("noticed", it) }
    end
end
