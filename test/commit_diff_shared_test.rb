# frozen_string_literal: true

require "test_helper"
require_relative "support/staged_card"

# Pieces holding one staged tree draw its diff once; a diff's own header
# lines are not drawn; a summary has its Open all button.
class CommitDiffSharedTest < ViewerTest
    include StagedCard

    SAME = "Same staged tree as</strong>"
    ADDED = '<span class="diff-line is-add">+two</span>'
    HEADS = ["diff --git", "index ", "--- ", "+++ ", "new file mode"].freeze

    def both(second_text = nil)
        stage("a.txt", "one\ntwo\n")
        second
        awaiting
        stage("b.txt", second_text) if second_text
        ledger("piece", "P2", "--diff")
        [pane("P1"), pane("P2")]
    end

    # The change section of the pane of item `id`.
    def pane(id)
        sign_in
        https "/l/#{@lid}/pane/#{id}"
        last_response.body[%r{<section[^>]*data-section="change".*?</section>}m]
    end

    # A pane is one piece's own request: it draws its diff whole, whatever
    # another piece holds.
    def test_two_pieces_holding_one_tree_each_draw_the_diff_in_their_pane
        first, later = both

        assert_equal 2, (first + later).scan(ADDED).size
        assert_includes first, "Staged diff:"
        assert_includes later, "Staged diff:"
        refute_includes later, SAME
    end

    def test_two_pieces_holding_different_trees_draw_both
        html = both("three\n").join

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
