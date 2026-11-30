# frozen_string_literal: true

require "test_helper"
require_relative "support/staged_card"

# Pieces holding one staged tree draw its diff once; a diff's own header
# lines are not drawn; a summary has its Open all button.
class CommitDiffSharedTest < ViewerTest
    include StagedCard

    SAME = 'Same staged tree as</strong> <a href="#p-P1">P1</a>'
    ADDED = '<span class="diff-line is-add">+two</span>'
    HEADS = ["diff --git", "index ", "--- ", "+++ ", "new file mode"].freeze

    def both(second_text = nil)
        stage("a.txt", "one\ntwo\n")
        second
        awaiting
        stage("b.txt", second_text) if second_text
        ledger("piece", "P2", "--diff")
        page
    end

    def test_two_pieces_holding_one_tree_draw_the_diff_once
        html = both
        later = html[%r{<li[^>]* id="p-P2".*?</section>}m]

        assert_equal 1, html.scan(ADDED).size
        assert_includes html[%r{<li[^>]* id="p-P1".*?</section>}m],
                        "Staged diff:"
        assert_includes later, SAME
        refute_includes later, "diff-line"
    end

    def test_two_pieces_holding_different_trees_draw_both
        html = both("three\n")

        assert_equal 2, html.scan("Staged diff:").size
        refute_includes html, "Same staged tree"
    end

    def test_the_header_lines_are_dropped_and_the_hunks_kept
        stage("a.txt", "one\n-- two\n")
        awaiting
        html = card

        HEADS.each { refute_includes html, %(">#{it}), it }
        assert_includes html, '<span class="diff-line is-hunk">@@'
        assert_includes html, '<span class="diff-line is-add">+-- two</span>'
    end

    def test_a_summary_has_an_open_all_button
        stage("a.txt", "x\n" * 70)
        awaiting

        assert_includes card, '<button type="button" class="diff-toggle">' \
                              "Open all</button>"
    end
end
