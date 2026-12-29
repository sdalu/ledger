# frozen_string_literal: true

require "test_helper"
require_relative "support/threads_layout"

# The links the Map draws between a thread and what it waits on
# (public/threads_layout.js), run under node on the small tree of the
# layout test, where P4 waits on P3 and P2 on P4.
class ThreadsLayoutLinksTest < Minitest::Test
    include ThreadsLayoutSupport

    def links(open = "() => true")
        run_js("L.map(tree, #{open}).links")
    end

    def test_a_link_runs_from_what_is_waited_on_to_what_waits
        link = links.find { it["to"] == "P2" }
        at = boxes

        assert_equal "P4", link["from"]
        assert_equal [at["P4"]["x"], at["P2"]["x"] + at["P2"]["w"]],
                     link.values_at("x1", "x2"), "left of P4 to right of P2"
    end

    def test_two_boxes_of_one_column_are_linked_on_their_right
        link = links.find { it["to"] == "P4" }
        at = boxes
        right = at["P3"]["x"] + at["P3"]["w"]

        assert_equal "P3", link["from"]
        assert_equal [right, right], link.values_at("x1", "x2")
        assert_operator link["c1x"], :>, right
    end

    def test_a_link_is_apart_from_the_trees_edges
        link = links.first
        at = boxes[link["from"]]

        assert_operator link["y1"], :>, at["y"] + (at["h"] / 2)
    end

    def test_a_link_to_a_hidden_thread_ends_at_the_one_that_hides_it
        pairs = links('id => id !== "P1"').map { it.values_at("from", "to") }

        assert_equal [%w[P1 P2]], pairs
    end

    def test_a_pair_is_linked_once
        twice = 'tree.map(n => n.id === "P2" ? {...n, waits: ["P4", "P4"]} : n)'
        into = run_js("L.map(#{twice}, () => true).links").map { it["to"] }

        assert_equal 1, into.count("P2")
    end
end
