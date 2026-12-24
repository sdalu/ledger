# frozen_string_literal: true

require "test_helper"
require_relative "threads_tree_test"

# A thread marked done with live or waiting threads inside it keeps its
# own state and carries how many: the fixture's first goal is done, and
# most of its items are not.
class ThreadsInsideTest < Minitest::Test
    include ThreadReadings

    def tree = Tree.new(*ThreadsTreeTest.built)

    def test_a_done_goal_counts_the_live_and_waiting_threads_inside_it
        tree = tree()
        inside = tree.nodes.select do |node|
            node.parent == "G1" && %i[live waiting].include?(node.state)
        end

        assert_equal :done, tree["G1"].state
        assert_equal inside.length, tree["G1"].open_inside
        assert_operator tree["G1"].open_inside, :>, 0
    end

    def test_a_thread_that_is_not_done_counts_nothing
        tree = tree()

        assert_equal [0], tree.nodes.reject { it.state == :done }
                              .map(&:open_inside).uniq
    end

    def test_a_done_thread_with_nothing_live_inside_counts_nothing
        assert_equal 0, tree["P6"].open_inside
    end

    def test_the_page_data_carries_the_count
        node = LedgerViewer::Render::ThreadsPage.node(tree["G1"])

        assert_equal tree["G1"].open_inside, node[:inside]
    end
end
