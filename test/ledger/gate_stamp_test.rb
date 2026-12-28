# frozen_string_literal: true

require_relative "../support/hook_repo"

# What the gate said about a tree, as the commit check and the viewer read
# it: bin/gate-run.sh's verdict for the staged tree, in this environment.
class GateStampTest < HookRepoCase
    def test_gate_run_is_called_without_the_compat_path
        saved = ENV.fetch("PATH")
        ENV["PATH"] = "/compat/linux/bin:/usr/bin:/compat/linux/usr/bin:/bin"

        assert_equal({ "PATH" => "/usr/bin:/bin" },
                     Ledger::GateStamp.native_env)
    ensure
        ENV["PATH"] = saved
    end

    def test_a_tree_gate_run_passed_is_stamped
        tested = tree

        refute Ledger::GateStamp.stamped?(@repo, tested)
        assert_predicate run_gate.first, :success?
        assert Ledger::GateStamp.stamped?(@repo, tested)
    end

    def test_the_verdict_says_why_a_tree_is_not_green
        green, said = Ledger::GateStamp.verdict(@repo, tree)

        refute green
        assert_includes said, "no green full run of tree #{tree}"
    end

    def test_a_tree_gate_run_did_not_pass_is_not_stamped
        stage(".gate", "false\n")
        run_gate

        refute Ledger::GateStamp.stamped?(@repo, tree)
    end

    def test_another_tree_is_not_stamped
        run_gate
        stage("a.txt", "two\n")

        refute Ledger::GateStamp.stamped?(@repo, tree)
    end

    def test_a_tree_without_a_gate_is_not_stamped
        git("rm", "-q", "--cached", ".gate")

        refute Ledger::GateStamp.stamped?(@repo, tree)
    end

    def test_nothing_is_stamped_without_a_tree_or_a_directory
        refute Ledger::GateStamp.stamped?(@repo, nil)
        refute Ledger::GateStamp.stamped?(File.join(@dir, "gone"), tree)
    end

    def test_a_worktree_shares_the_verdicts_of_its_repository
        run_gate
        tested = tree
        other = File.join(@dir, "worktree")
        system("git", "-C", @repo, "worktree", "add", "-q", "--detach",
               other, exception: true)

        assert Ledger::GateStamp.stamped?(other, tested)
        assert_equal Ledger::GateStamp.repo_id(@repo),
                     Ledger::GateStamp.repo_id(other)
    end

    def test_the_last_green_tree_of_a_repository_is_read_without_the_gate
        assert_nil Ledger::GateStamp.last_green(@repo)
        run_gate
        first = tree
        stage("a.txt", "two\n")
        run_gate

        assert_equal tree, Ledger::GateStamp.last_green(@repo)
        refute_equal first, Ledger::GateStamp.last_green(@repo)
        assert_nil Ledger::GateStamp.last_green(File.join(@dir, "gone"))
    end
end
