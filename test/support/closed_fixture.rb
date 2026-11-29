# frozen_string_literal: true

require "tmpdir"

require_relative "ledger_commands"

# A ledger closed unfinished, for test/browser/closed.cjs, which reads
# its read-only page: a decision, a question open and a piece planned
# when `close --abandon` drops them, so the record holds a dropped
# piece with its links page; a question answered for an option that has
# a picture, and a verified piece with its before and after, which the
# record draws beside them. Made by bin/ledger's words in the caller's
# journal.
module ClosedFixture
    GOAL = ["--goal", "a page for what is closed",
            "--title", "Closed page", "--short", "read-only",
            "--date", "2026-11-19"].freeze

    QUESTION = ["which name?", "--title", "Name choice",
                "--problem", "two names", "--risk", "2/10 — a rename",
                "--choices",
                "A = the short name; slow | B = the long name; slow",
                "--recommend", "A, it is shorter",
                "--no-picture", "a choice of words"].freeze

    LOOK = ["which look?", "--title", "Look choice",
            "--problem", "two looks", "--risk", "2/10 — a restyle",
            "--choices",
            "A = flat; slow | B = deep; slow", "--recommend", "A, simpler",
            "--no-picture", "each option carries its own"].freeze

    SHOWN = ["new", "--title", "restyle the card", "--route",
             "sonnet, effort: low", "--status", "verified",
             "--verified-by", "me", "--evidence", "seen"].freeze

    # The pictures: [file name, fill colour].
    PICTURES = [%w[flat #9cc], %w[deep #369], %w[before #ccc],
                %w[after #6a6]].freeze

    def self.build(journal, address)
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        opening(run)
        Dir.mktmpdir { shown(run, it) }
        run.call("close", "--abandon")
    end

    # The goal, a question and a piece left open, a decision.
    def self.opening(run)
        run.call("new", *GOAL)
        run.call("ask", *QUESTION)
        run.call("piece", "new", "--route", "sonnet, effort: low",
                 "--title", "rename the page", "--for", "D1")
        run.call("decide", "keep the old name — it works", "--by", "user",
                 "--date", "2026-11-19")
    end

    # The answered question and the verified piece, with their pictures.
    def self.shown(run, dir)
        run.call("ask", *LOOK)
        draw(dir)
        { "flat" => "A", "deep" => "B" }.each do |name, label|
            run.call("mockup", File.join(dir, "#{name}.svg"), "--question",
                     "O2", "--choice", label)
        end
        run.call("piece", *SHOWN)
        sides(run, dir)
        run.call("answer", "O2", "--decision", "\"A = flat\" — simpler")
    end

    # The pictures' files, in DIR.
    def self.draw(dir)
        PICTURES.each do |name, fill|
            File.write(File.join(dir, "#{name}.svg"), svg(fill))
        end
    end

    # P2's before and after.
    def self.sides(run, dir)
        %w[before after].each do |role|
            run.call("mockup", File.join(dir, "#{role}.svg"), "--piece", "P2",
                     "--#{role}")
        end
    end

    def self.svg(fill)
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 90 60">' \
            "<rect width=\"90\" height=\"60\" fill=\"#{fill}\"/></svg>"
    end
end
