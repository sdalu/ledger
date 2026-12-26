# frozen_string_literal: true

require "digest"

require_relative "ledger_commands"
require_relative "past_clock"

# The ledgers of the index tests, made by bin/ledger's words in the
# viewer's journal: `world` holds `thesis` (two live goals, a question
# asked, a piece planned and one deferred), a subproject `figures` under
# thesis:G1 (a question asked, a piece out) and `parked`, a second ledger
# beside it, in the same place, under nothing.
module IndexFixture
    include PastClock

    GOALS = [["--goal", "write the thesis", "--title", "Write the thesis",
              "--short", "the thesis", "--date", "2026-11-19"],
             ["--quote", "and prepare the defence", "--title",
              "Prepare the defence", "--short", "the defence",
              "--date", "2026-11-20"]].freeze

    ROUTE = "sonnet, effort: low"

    def question(title, risk = 4)
        ["which #{title}?", "--title", title, "--problem", "two",
         "--risk", "#{risk}/10 — meh",
         "--choices", "A = #{title} one; none | B = #{title} two; none",
         "--recommend", "A, simple", "--no-picture", "a choice of words"]
    end

    # The address of the ledger NAME (and SUFFIX: LEDGER-SUFFIX.md).
    def address(name, suffix = nil)
        file = suffix ? "LEDGER-#{suffix}.md" : "LEDGER.md"
        File.join(@dir, name, ".claude", file)
    end

    # The viewer's lid of the ledger at ADDRESS.
    def lid(address) = Digest::SHA1.hexdigest(address)[0, 10]

    # `ledger WORD ADDRESS ARGS...` in the viewer's journal.
    def ledger(word, address, *)
        LedgerCommands.run(@journal, word, address, *)
    end

    # A ledger NAME with its goals (the first only unless two) made at
    # ADDRESS; returns the address.
    def make(address, *goals, under: nil, beside: false)
        extra = under ? ["--under", under] : []
        extra += ["--confirmed", "the user asked for a second ledger"] if beside
        ledger("new", address, *goals.first, *extra)
        goals[1..].each { ledger("goal", address, *it) }
        address
    end

    def world
        @thesis = make(address("thesis"), *GOALS)
        ledger("goal", @thesis, "G1", "--next", "outline the chapters")
        ledger("ask", @thesis, *question("Which template"))
        ledger("piece", @thesis, "new", "--route", ROUTE, "--title",
               "Draft chapter two", "--parent", "G1", "--next",
               "write the outline")
        ledger("piece", @thesis, "new", "--route", ROUTE, "--title",
               "Typeset the annex",
               "--status", "deferred", "--until", "the draft is done")
        subproject
    end

    def subproject
        @figures = make(address("thesis", "figures"), GOALS.first,
                        under: "#{@thesis}:G1", beside: true)
        ledger("ask", @figures, *question("Which palette"))
        ledger("piece", @figures, "new", "--route", ROUTE, "--title",
               "Draw the plots",
               "--status", "out", "--session", "s1")
    end

    def page
        sign_in
        https "/"
        last_response.body
    end

    # The markup of the row (li.node) of the ledger at ADDRESS, with the
    # rows under it: from its <li> to the one that closes it.
    def row(html, address)
        mark = /<li class="node[^"]*" data-key="n:#{lid(address)}">/
        start = html.index(mark)
        return unless start

        depth = 0
        html[start..].scan(%r{<li\b|</li>}) do
            depth += Regexp.last_match[0] == "</li>" ? -1 : 1
            return html[start, Regexp.last_match.end(0)] if depth.zero?
        end
        nil
    end
end
