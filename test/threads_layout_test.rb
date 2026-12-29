# frozen_string_literal: true

require "test_helper"
require_relative "support/threads_layout"

# The geometry of the threads page's Map (public/threads_layout.js), run
# under node on a small tree: where each box stands, what a fold hides and
# the order the boxes are drawn in.
class ThreadsLayoutTest < Minitest::Test
    include ThreadsLayoutSupport

    def test_a_column_for_each_depth
        at = boxes

        assert_equal [0, 1, 1, 2, 2, 0],
                     values(at, %w[G1 P1 P2 P3 P4 G2], "depth")
    end

    def test_a_leaf_takes_the_next_row
        at = boxes
        pitch = at["P4"]["y"] - at["P3"]["y"]

        assert_equal [26, 26 + pitch, 26 + (2 * pitch)],
                     values(at, %w[P3 P4 P2], "y")
    end

    def test_a_parent_stands_midway_between_its_first_and_last_child
        at = boxes
        mid = ->(*ids) { values(at, ids, "y").sum / 2.0 }

        assert_in_delta mid.call("P3", "P4"), at["P1"]["y"]
        assert_in_delta mid.call("P1", "P2"), at["G1"]["y"]
    end

    def test_a_column_starts_past_the_widest_box_of_the_one_before
        at = boxes

        assert_equal [12, 12 + at["G1"]["w"] + 64], values(at, %w[G1 P1], "x")
        assert_equal at["P1"]["x"], at["P2"]["x"]
    end

    def test_the_goals_stand_side_by_side_on_the_first_row
        at = boxes
        ids = %w[G1 P1 P2 P3 P4]
        right = values(at, ids, "x").zip(values(at, ids, "w")).map(&:sum).max

        assert_equal 26, at["G2"]["y"]
        assert_operator at["G2"]["x"], :>=, right + 30 + 64
    end

    def test_the_map_is_as_wide_as_all_the_goals
        map = run_js("L.map(tree, () => true)")
        at = boxes

        assert_operator map["width"], :>, at["G2"]["x"] + at["G2"]["w"]
    end

    def test_a_box_is_as_wide_as_its_text_within_bounds
        at = boxes

        assert_equal [240, 124], values(at, %w[P2 P3], "w")
        assert_operator at["P1"]["w"], :>, at["P3"]["w"]
    end

    def test_a_long_title_wraps_to_two_lines_and_ends_in_an_ellipsis
        at = boxes

        assert_equal 2, at["P2"]["lines"].length
        assert at["P2"]["lines"].last.end_with?("…")
        assert_equal ["first leaf"], at["P3"]["lines"]
    end

    def test_a_closed_thread_hides_what_is_under_it_and_counts_it
        at = boxes('id => id !== "P1"')

        drawn = at.keys.sort_by { at[it]["y"] }

        assert_equal %w[P1 G1 P2], drawn - ["G2"]
        assert_equal [2, 0], values(at, %w[P1 G1], "hidden")
        assert_equal 26, at["P1"]["y"], "it takes the first row, as a leaf"
    end

    def test_a_header_word_and_a_group_without_a_code_size_the_box
        node = '{ id: "G1/piece", parent: null, children: [], title: "", ' \
               'state: "group", group: true, word: "16 pieces" }'
        wider = node.sub("16 pieces", "16 pieces and some more words")
        plain = run_js("L.map([#{node}], () => true).boxes").first
        long = run_js("L.map([#{wider}], () => true).boxes").first

        assert_equal [], plain["lines"]
        assert_equal 0, plain["codeW"]
        assert_operator long["w"], :>, plain["w"]
    end

    def test_a_fold_gives_its_rows_back
        open = run_js("L.map(tree, () => true).height")
        closed = run_js('L.map(tree, id => id !== "G1").height')

        assert_operator closed, :<, open
    end

    def test_an_edge_runs_from_the_right_of_a_parent_to_the_left_of_a_child
        edges = run_js("L.map(tree, () => true).edges")
        edge = edges.find { it["to"] == "P3" }
        at = boxes

        assert_equal "P1", edge["from"]
        assert_equal [at["P1"]["x"] + at["P1"]["w"], at["P3"]["x"]],
                     edge.values_at("x1", "x2")
    end

    def test_the_boxes_come_in_the_order_the_drawing_reads
        order = run_js("L.map(tree, () => true).boxes.map(b => b.id)")

        assert_equal %w[P3 G2 P1 P4 G1 P2], order
    end
end
