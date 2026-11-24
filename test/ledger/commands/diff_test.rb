# frozen_string_literal: true

require "json"
require "open3"

require_relative "piece_test"

# `piece P<n> --awaits commit` and `piece P<n> --diff`: the staged diff of
# the ledger's project captured into the journal, in a scratch git
# repository, never by a hook.
class DiffTest < PieceCase
    def setup
        super
        @repo = File.join(@dir, "project")
        FileUtils.mkdir_p(@repo)
        @path = File.join(@repo, "LEDGER.md")
        git("init", "-q")
        git("config", "user.name", "t")
        git("config", "user.email", "t@example.invalid")
        ok("new", @path, *GOAL)
        ok("piece", @path, *NEW, *ROUTE, *CASE, "--no-picture", "w",
           "--status", "verified", "--verified-by", "me", "--evidence", "green")
    end

    def git(*) = Open3.capture2e("git", "-C", @repo, *)
    def piece(*) = ok("piece", @path, "P1", *)
    def held = db[:piece_diffs].select_map(%i[tree repo diff size])

    def stage(name, text)
        File.write(File.join(@repo, name), text)
        git("add", name)
    end

    def test_awaiting_commit_captures_the_staged_diff_and_its_tree
        stage("a.txt", "one\ntwo\n")
        out = piece("--awaits", "commit")
        tree, repo, diff, size = held.first

        assert_includes out, "diff: stored +2 -0, tree #{tree[0, 7]}"
        assert_equal git("write-tree").first.strip, tree
        assert_equal Ledger::GateStamp.repo_id(@repo), repo
        assert_includes diff, "+two"
        assert_equal diff.bytesize, size
    end

    def test_the_word_refreshes_and_replaces_the_one_held
        stage("a.txt", "one\n")
        piece("--awaits", "commit")
        stage("a.txt", "one\nthree\n")
        piece("--diff")

        assert_equal 1, held.size
        assert_includes held.first[2], "+three"
    end

    def test_an_empty_index_stores_nothing_and_says_so
        out = piece("--awaits", "commit")

        assert_includes out, "diff: nothing is staged; none stored"
        assert_empty held
    end

    def test_a_long_diff_is_cut_after_a_whole_line_and_says_so
        stage("big.txt", "#{"x" * 99}\n" * 7000)
        out = piece("--diff")
        _, _, diff, size = held.first

        assert_operator diff.bytesize, :<=, Ledger::StagedDiff::CAP
        assert_operator size, :>, Ledger::StagedDiff::CAP
        assert diff.end_with?("\n")
        assert_includes out, "(cut at 512 KiB of"
    end

    def test_a_binary_file_is_kept_as_gits_binary_line
        File.binwrite(File.join(@repo, "b.bin"), "\x00\x01\xFF".b)
        git("add", "b.bin")
        piece("--diff")

        assert_includes held.first[2], "Binary files"
    end

    def shown = JSON.parse(ok("show", @path, "--json"))["pieces"][0]["diff"]

    def test_the_diff_is_in_the_json
        stage("a.txt", "one\n")
        piece("--diff")

        assert_equal held.first[0], shown["tree"]
        assert_includes shown["text"], "+one"
    end

    def test_the_capture_is_undone_with_the_write
        stage("a.txt", "one\n")
        piece("--diff")
        ok("undo", @path)

        assert_empty held
    end

    def test_a_project_that_is_no_working_tree_refuses_the_word
        FileUtils.rm_rf(File.join(@repo, ".git"))
        assert_refused("piece", @path, "P1", "--diff", "not a git working tree")
    end

    def test_a_dry_run_stores_nothing
        stage("a.txt", "one\n")
        piece("--diff", "--dry-run")

        assert_empty held
    end
end
