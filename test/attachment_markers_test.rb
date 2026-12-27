# frozen_string_literal: true

require "test_helper"
require_relative "support/staged_card"

# The attachments marker on the rows of a ledger's page: the nodes the
# page's script draws its views from carry the counts by kind, the
# Record's rows carry the marker, the legend names the glyphs, and an
# item with nothing to look at carries none.
class AttachmentMarkersTest < ViewerTest
    include StagedCard

    DATA = %r{<script type="application/json" data-threads-data>(.*?)</script>}m

    # P1: two pictures, and a diff once awaiting its commit word; O1: a
    # mockup page and a text figure; P2: nothing.
    def setup
        super
        stage("a.txt", "one\ntwo\n")
        place_piece("before.svg")
        place_piece("after.svg")
        ledger("piece", *plain_piece)
        place("site.html" => "<p>x</p>", "table.txt" => "a | b\n")
        awaiting
    end

    # A piece that awaits nothing, so no diff is captured for it.
    def plain_piece
        PIECE.first(PIECE.index("--awaits"))
             .map { it == "Fix the reorder" ? "Second" : it }
    end

    def place_piece(name)
        file = File.join(@dir, name)
        File.write(file, "<svg/>")
        side = name.start_with?("before") ? "--before" : "--after"
        ledger("mockup", file, "--piece", "P1", side)
    end

    def nodes
        sign_in
        https "/l/#{@lid}"
        JSON.parse(last_response.body[DATA, 1])["nodes"].to_h { [it["id"], it] }
    end

    def record
        sign_in
        https "/l/#{@lid}/record"
        last_response.body
    end

    def test_a_piece_node_counts_its_pictures_and_its_diff
        assert_equal({ "picture" => 2, "diff" => 1 }, nodes["P1"]["attach"])
    end

    def test_a_question_node_counts_a_page_and_a_figure
        assert_equal({ "page" => 1, "figure" => 1 }, nodes["O1"]["attach"])
    end

    def test_an_item_without_attachments_has_no_counts
        assert_empty nodes["P2"]["attach"]
        assert_empty nodes["G1"]["attach"]
    end

    def test_a_settled_piece_row_of_the_record_carries_the_marker
        row = record[%r{<li[^>]* id="piece-P1".*?</li>}m]

        assert_includes row, %(data-att="P1")
        assert_includes row, %(aria-label="2 pictures, a diff")
    end

    def test_a_piece_row_without_attachments_carries_none
        row = record[%r{<li[^>]* id="piece-P2".*?</li>}m]

        refute_includes row, "thr-att"
    end

    def test_an_open_question_of_the_raid_fold_carries_the_marker
        html = record[%r{<h3>Open questions.*?</ul>}m]

        assert_includes html, %(data-att="O1")
        assert_includes html, %(aria-label="a page, a figure")
    end

    def test_the_legend_names_each_glyph_beside_the_states
        html = sign_in && (https "/l/#{@lid}") && last_response.body
        legend = html[%r{aria-label="Attachments">.*?</ul>}m]

        assert_equal %w[picture page figure diff],
                     legend.scan(%r{</svg> (\w+)</span>}).flatten
    end

    def test_the_pane_has_what_a_marker_opens
        sign_in
        https "/l/#{@lid}/pane/P1"

        assert_includes last_response.body, %(data-key="pics")
        assert_includes last_response.body, %(data-section="change")
    end
end
