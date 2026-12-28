# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "open3"
require "stringio"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)
require "ledger/cli"
require_relative "git_repo"

# A scratch git repository with a base commit holding its gate (.gate, and
# .gate-env, whose one command makes $GATE_TEST_KEY part of the
# environment key), one staged file on top, and a journal path of its own,
# for the gate verdict and the pre-commit hook; nothing here installs a
# hook anywhere else.
class HookRepoCase < Minitest::Test
    include GitRepo

    def setup
        @dir = Dir.mktmpdir("hook-repo")
        @repo = File.join(@dir, "repo")
        @journal = File.join(@dir, "state", "journal.db")
        @saved = ENV.fetch("LEDGER_JOURNAL", nil)
        ENV["LEDGER_JOURNAL"] = @journal
        init_repo
        base_commit
        stage("a.txt", "one\n")
    end

    def teardown
        ENV["LEDGER_JOURNAL"] = @saved
        FileUtils.rm_rf(@dir)
    end

    private

    def init_repo
        FileUtils.mkdir_p(@repo)
        git("init", "-q")
        git("config", "user.name", "t")
        git("config", "user.email", "t@example.invalid")
    end

    def base_commit
        stage(".gate", "true\n")
        stage(".gate-env", "printenv GATE_TEST_KEY\n")
        git("commit", "-q", "-m", "base")
    end

    def install = assert_equal(0, run_cli("githook", "install", @repo).first)

    def tree = Ledger::GateStamp.tree(@repo)
    def head = git("rev-parse", "HEAD").first.strip

    # bin/gate-run.sh run in @repo, under ENV; [status, output].
    def run_gate(env = {})
        out, status = Open3.capture2e(env, Ledger::GateStamp::GATE_RUN, "run",
                                      chdir: @repo)
        [status, out]
    end

    # -> [exit status, stdout, stderr] of one ledger command.
    def run_cli(*argv)
        out = StringIO.new
        err = StringIO.new
        code = Ledger::CLI.run(argv, out:, err:)
        [code, out.string, err.string]
    end

    def stage(name, text)
        File.write(File.join(@repo, name), text)
        git("add", name)
    end

    # An executable hook file at PATH running BODY.
    def hook_file(path, body)
        File.write(path, "#!/bin/sh\n#{body}\n")
        File.chmod(0o755, path)
    end

    def hooks_dir = File.join(@repo, ".git", "hooks")

    # A commit as a Claude session makes it (CLAUDECODE set) or by hand
    # (unset); [status, output].
    def commit(claude:, env: {})
        env = { "LEDGER_JOURNAL" => @journal, "CLAUDECODE" => claude }
              .merge(env)
        out, status = Open3.capture2e(env, "git", "-C", @repo, "commit",
                                      "-q", "-m", "x")
        [status, out]
    end
end
