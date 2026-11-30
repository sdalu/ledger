# frozen_string_literal: true

require "fileutils"
require "open3"

require_relative "ledger_commands"

# Two pieces awaiting their commit word over one staged tree of three
# files, one of them long and wide, for test/browser/commit_diff.cjs: P1
# draws the diff, P2 says it holds the same tree. The project is a
# repository made beside the ledger, never the checkout under test. Made
# by bin/ledger's words in the caller's journal.
module DiffFixture
    GOAL = ["--goal", "a staged diff awaits its commit word",
            "--title", "Staged diff", "--short", "a diff",
            "--date", "2026-11-19"].freeze

    PIECE = ["--route", "sonnet, effort: low", "--status", "verified",
             "--verified-by", "me", "--evidence", "suite green",
             "--problem", "the fix is not committed",
             "--risk", "2/10 — the fix waits", "--no-picture", "wording",
             "--awaits", "commit",
             "--scope", "commit = the two files"].freeze

    # [name, body]: a long and wide file, and two short ones.
    FILES = [["long.txt",
              "#{(1..160).map { "line #{it} #{"wide " * 40}" }.join("\n")}\n"],
             ["short.txt", "one\ntwo\n"],
             ["more.txt", "three\n"]].freeze

    def self.build(journal, address)
        stage(File.dirname(address, 2))
        run = lambda do |word, *args|
            LedgerCommands.run(journal, word, address, *args)
        end
        run.call("new", *GOAL)
        [1, 2].each do |number|
            run.call("piece", "new", "--title", "Fix number #{number}", *PIECE)
            run.call("piece", "P#{number}", "--diff")
        end
    end

    def self.stage(project)
        FileUtils.mkdir_p(File.join(project, ".claude"))
        vcs(project, "init", "-q")
        FILES.each { File.write(File.join(project, it.first), it.last) }
        vcs(project, "add", *FILES.map(&:first))
    end

    def self.vcs(project, *)
        out, status = Open3.capture2e("git", "-C", project, *)
        raise "git failed: #{out}" unless status.success?
    end
end
