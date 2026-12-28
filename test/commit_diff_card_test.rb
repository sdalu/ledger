# frozen_string_literal: true

require "test_helper"
require_relative "support/staged_card"

# A piece awaiting its commit word draws the staged diff the journal holds
# for it: a few lines inline, else a summary with one closed fold per file.
class CommitDiffCardTest < ViewerTest
    include StagedCard

    def test_a_small_diff_is_drawn_inline_coloured_by_line
        stage("a.txt", "one\ntwo\n")
        awaiting
        html = card

        assert_includes html, "Staged diff:"
        assert_includes html, '<span class="diff-line is-add">+two</span>'
        refute_includes html, "<details class=\"diff-file\""
    end

    def test_a_large_diff_is_a_summary_with_a_closed_fold_per_file
        stage("a.txt", "x\n" * 70)
        stage("b.txt", "y\n")
        stage("c.bin", "\x00\x01".b)
        awaiting
        html = card

        assert_equal 3, html.scan('<details class="diff-file"><summary>').size
        refute_match(/<details[^>]* open/, html)
        assert_includes html, '<span class="add">+70</span>'
        assert_includes html, '<span class="diff-what">fix the order in a.txt'
        assert_includes html, '<span class="diff-binary">binary</span>'
    end

    def test_a_verdict_for_another_tree_is_said
        stage("a.txt", "one\n")
        awaiting
        gate = File.join(@repo, ".git", "gate")
        FileUtils.mkdir_p(gate)
        File.write(File.join(gate, "verdicts"),
                   "#{"f" * 40} env gate green 2026-12-27T10:00:00\n")

        assert_includes card, "The gate last passed for another tree (fffffff)"
    end

    def test_no_verdict_says_nothing
        stage("a.txt", "one\n")
        awaiting

        refute_includes card, "The gate last passed"
    end

    def test_a_piece_without_a_diff_says_nothing_was_captured
        html = card

        assert_includes html, '<section class="commit-diff is-none"'
        assert_includes html, "No staged diff:</strong> nothing was captured"
        refute_includes html, "Staged diff:"
    end

    def test_a_piece_without_a_diff_and_without_a_git_tree_says_so
        FileUtils.rm_rf(File.join(@repo, ".git"))
        html = card

        assert_includes html, "no git working tree at #{@repo}/.claude"
        refute_includes html, "nothing was captured"
    end

    def test_the_head_names_the_checkout_and_branch_the_capture_read
        git("symbolic-ref", "HEAD", "refs/heads/work")
        stage("a.txt", "one\n")
        awaiting

        assert_includes card, ' from <code class="diff-place">' \
                              "#{File.realpath(@repo)}</code> on " \
                              '<code class="diff-branch">work</code>'
    end

    def test_a_row_captured_before_the_columns_draws_no_checkout
        stage("a.txt", "one\n")
        awaiting
        @journal.db[:piece_diffs].update(place: nil, branch: nil)
        html = card

        assert_includes html, "Staged diff:"
        refute_includes html, "diff-place"
        refute_includes html, "diff-branch"
    end
end
