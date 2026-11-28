# frozen_string_literal: true

require "open3"

require_relative "diff_case"

# `piece P<n> --diff PATH`: the staged diff of a worktree of the
# ledger's repository, never of another repository.
class DiffWorktreeTest < DiffCase
    # A worktree of the repository with "two" added to a.txt and staged.
    def worktree
        stage("a.txt", "one\n")
        git("commit", "-qm", "a")
        tree = File.join(@dir, "wt")
        git("worktree", "add", "-q", tree)
        File.write(File.join(tree, "a.txt"), "one\ntwo\n")
        Open3.capture2e("git", "-C", tree, "add", "a.txt")
        tree
    end

    def test_a_worktree_named_gives_its_staged_diff
        tree = worktree
        out = piece("--awaits", "commit", "--diff", tree)
        _, repo, diff, = held.first

        assert_includes out, "diff: stored +1 -0"
        assert_includes diff, "+two"
        assert_equal Ledger::GateStamp.repo_id(tree), repo
    end

    def test_a_path_of_another_repository_is_refused
        other = File.join(@dir, "other")
        FileUtils.mkdir_p(other)
        Open3.capture2e("git", "-C", other, "init", "-q")
        assert_refused("piece", @path, "P1", "--diff", other,
                       "no working tree of the repository")
        assert_empty held
    end
end
