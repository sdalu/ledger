# frozen_string_literal: true

require_relative "ledger_commands"

# The ledgers of test/browser/index.cjs, in the browser run's journal: the
# one at ADDRESS (two live goals, six questions asked, a piece planned and
# one deferred), a subproject of its first goal beside it (a question, a
# piece out), and another project in a place of its own with a question.
module IndexWorld
    ROUTE = "sonnet, effort: low"
    GOALS = [["--goal", "write the thesis", "--title", "Write the thesis",
              "--short", "the thesis", "--date", "2026-11-19"],
             ["--quote", "and prepare the defence", "--title",
              "Prepare the defence", "--short", "the defence",
              "--date", "2026-11-20"]].freeze
    TITLES = %w[template font margin binding paper cover].freeze

    def self.build(journal, address)
        run = lambda do |where, word, *args|
            LedgerCommands.run(journal, word, where, *args)
        end
        journal.transaction do
            main(run, address)
            figures(run, address.sub("LEDGER.md", "LEDGER-figures.md"),
                    address)
            apart(run, address.sub("/.claude/LEDGER.md",
                                   "-other/.claude/LEDGER.md"))
        end
    end

    def self.apart(run, address)
        run.call(address, "new", *GOALS.first)
        run.call(address, "ask", *question("Which journal"))
    end

    def self.main(run, address)
        run.call(address, "new", *GOALS.first)
        run.call(address, "goal", *GOALS.last)
        run.call(address, "goal", "G1", "--next", "outline the chapters")
        TITLES.each { run.call(address, "ask", *question("Which #{it}")) }
        piece(run, address, "Draft chapter two", "--parent", "G1")
        piece(run, address, "Typeset the annex", "--status", "deferred",
              "--until", "the draft is done")
    end

    def self.figures(run, sub, address)
        run.call(sub, "new", *GOALS.first, "--under", "#{address}:G1",
                 "--confirmed", "a subproject of the thesis")
        run.call(sub, "ask", *question("Which palette"))
        piece(run, sub, "Draw the plots", "--status", "out", "--session", "s1")
    end

    def self.piece(run, address, title, *flags)
        run.call(address, "piece", "new", "--route", ROUTE, "--title", title,
                 *flags)
    end

    def self.question(title)
        ["which #{title}?", "--title", title, "--problem", "two",
         "--risk", "4/10 — meh", "--no-picture", "words",
         "--choices", "A = #{title} one; none | B = #{title} two; none",
         "--recommend", "A, simple"]
    end
end
