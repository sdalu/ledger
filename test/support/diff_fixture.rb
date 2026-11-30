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

    # The scope: the commit's paths as one list, then one part naming a
    # file alone (the root README, not the one under hw/).
    SCOPE = "commit = hw/drivers/dw1000/include/dw1000/dw1000.h, " \
            "hw/drivers/dw1000/src/dw1000_send.c, " \
            "hw/drivers/dw1000/src/dw1000_recv.c, " \
            "tests/emulation/timing.c, tests/emulation/clock.c, " \
            "zephyr/Kconfig, docs/guide.md, docs/notes.md, long.txt; " \
            "README.md gets the new overview section"

    PIECE = ["--route", "sonnet, effort: low", "--status", "verified",
             "--verified-by", "me", "--evidence", "suite green",
             "--problem", "the fix is not committed",
             "--risk", "2/10 — the fix waits", "--no-picture", "wording",
             "--awaits", "commit", "--scope", SCOPE].freeze

    # Short files: name => lines.
    SHORT = {
        "hw/drivers/dw1000/include/dw1000/dw1000.h" => 35,
        "hw/drivers/dw1000/src/dw1000_send.c" => 25,
        "hw/drivers/dw1000/src/dw1000_recv.c" => 8,
        "hw/drivers/dw1000/include/dw1000/regs.h" => 12,
        "hw/drivers/dw1000/README.md" => 3,
        "tests/emulation/timing.c" => 32,
        "tests/emulation/clock.c" => 6,
        "zephyr/Kconfig" => 14,
        "README.md" => 2,
        "docs/guide.md" => 5,
        "docs/notes.md" => 4,
        "short.txt" => 2
    }.freeze

    # The body of a file of N lines, each saying NAME.
    def self.body(name, count)
        "#{(1..count).map { "#{name} #{it}" }.join("\n")}\n"
    end

    # [name, body]: a long and wide file, twelve short ones in
    # directories, and a binary one: fourteen.
    FILES = [["long.txt",
              "#{(1..160).map { "line #{it} #{"wide " * 40}" }.join("\n")}\n"],
             *SHORT.map { |name, count| [name, body(name, count)] },
             ["tests/data.bin", "\x00\x01".b]].freeze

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
        FILES.each do |name, body|
            path = File.join(project, name)
            FileUtils.mkdir_p(File.dirname(path))
            File.binwrite(path, body)
        end
        vcs(project, "add", *FILES.map(&:first))
    end

    def self.vcs(project, *)
        out, status = Open3.capture2e("git", "-C", project, *)
        raise "git failed: #{out}" unless status.success?
    end
end
