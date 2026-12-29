# frozen_string_literal: true

require "test_helper"
require_relative "support/threads_layout"

# The Map's selected path laid on one row (public/threads_layout.js, its
# third argument), run under node on the small tree of the layout test.
class ThreadsLayoutPathTest < Minitest::Test
    include ThreadsLayoutSupport

    # The boxes with the path (ids, root first) laid on one row.
    def on_path(ids)
        list = ids.map { "'#{it}'" }.join(", ")
        run_js("L.map(tree, () => true, new Set([#{list}])).boxes")
            .to_h { [it["id"], it] }
    end

    def test_a_path_stands_on_one_row_from_its_root_to_the_selection
        at = on_path(%w[G1 P1 P4])

        assert_equal 1, values(at, %w[G1 P1 P4], "y").uniq.length
    end

    def test_the_siblings_stand_above_and_below_the_path_row
        at = on_path(%w[G1 P1 P4])

        assert_operator at["P3"]["y"], :<, at["P4"]["y"]
        assert_operator at["P2"]["y"], :>, at["P4"]["y"]
        assert_equal 26, at["G2"]["y"], "a goal on its own row of its own"
    end

    def test_no_two_boxes_of_a_column_overlap_with_a_path
        at = on_path(%w[G1 P1 P3])
        pitch = at["P4"]["y"] - at["P3"]["y"]

        at.values.group_by { it["x"] }.each_value do |column|
            next if column.one?

            assert_operator min_gap(column), :>=, pitch
        end
    end

    # The smallest distance between two rows of `column`'s boxes.
    def min_gap(column)
        column.map { it["y"] }.sort.each_cons(2).map { |a, b| b - a }.min
    end

    def test_a_path_changes_only_the_rows
        plain = boxes
        at = on_path(%w[G1 P1 P4])

        %w[x w depth lines].each do |key|
            assert_equal plain.keys.map { plain[it][key] },
                         plain.keys.map { at[it][key] }, key
        end
    end

    def test_without_a_path_the_layout_is_the_one_of_the_tree
        none = run_js("L.map(tree, () => true, new Set()).boxes")

        assert_equal run_js("L.map(tree, () => true).boxes"), none
    end

    def test_a_path_into_a_closed_thread_ends_at_it
        open = 'id => id !== "P1"'
        at = run_js("L.map(tree, #{open}, new Set(['G1', 'P1'])).boxes")
             .to_h { [it["id"], it] }

        assert_equal at["G1"]["y"], at["P1"]["y"]
        assert_operator at["P2"]["y"], :>, at["P1"]["y"]
    end
end
