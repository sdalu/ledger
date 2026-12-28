# frozen_string_literal: true

require_relative "../support/hook_repo"

# The pre-commit check: a commit from a Claude session passes only a tree
# bin/gate-run.sh passed, in the environment it runs in; any other commit is
# warned of the lack and goes through.
class GithookCheckTest < HookRepoCase
    def test_a_claude_commit_is_refused_without_a_verdict
        install
        before = head
        status, out = commit(claude: "1")

        refute_predicate status, :success?
        assert_includes out, "commit refused"
        assert_equal before, head
    end

    def test_a_claude_commit_goes_through_on_a_tree_gate_run_passed
        install

        assert_predicate run_gate.first, :success?
        assert_predicate commit(claude: "1").first, :success?
    end

    def test_a_verdict_does_not_cover_another_tree
        install
        run_gate
        stage("b.txt", "more\n")
        status, out = commit(claude: "1")

        refute_predicate status, :success?
        assert_includes out, "no green full run of tree"
    end

    def test_a_red_run_is_no_verdict
        install
        stage(".gate", "false\n")
        status, = run_gate

        refute_predicate status, :success?
        refute_predicate commit(claude: "1").first, :success?
    end

    def test_a_verdict_of_another_environment_does_not_count
        install
        run_gate("GATE_TEST_KEY" => "one")

        refute_predicate commit_in("two"), :success?
        assert_predicate commit_in("one"), :success?
    end

    def test_a_hand_made_commit_is_warned_and_goes_through
        install
        status, out = commit(claude: nil)

        assert_predicate status, :success?
        assert_includes out, "warning: gate-run: no green full run"
        assert_equal 2, git("log", "--oneline").first.lines.size
    end

    private

    # The status of a Claude commit made with GATE_TEST_KEY set to KEY.
    def commit_in(key)
        commit(claude: "1", env: { "GATE_TEST_KEY" => key }).first
    end
end
