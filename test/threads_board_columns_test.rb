# frozen_string_literal: true

require "test_helper"
require_relative "support/threads_layout"

# The geometry of the threads page's Board (public/threads_layout.js), run
# under node on a small tree: a column per state, what each shows and what
# it hides.
class ThreadsBoardColumnsTest < Minitest::Test
    include ThreadsLayoutSupport

    def columns(states, cap, open = "")
        run_js("L.board(tree, #{JSON.generate(states)}, #{cap}, " \
               "new Set(#{JSON.generate(open.split)}))")
    end

    def ids(list) = list.map { it["id"] }

    def test_a_column_for_each_state_in_order
        list = columns(%w[live waiting done], 4)
        states = list.map { it["state"] }
        held = list.map { ids(it["items"]) }

        assert_equal %w[live waiting done], states
        assert_equal [%w[G1 P3], %w[P4], %w[P1 P2 G2]], held
    end

    def test_a_long_column_shows_the_cap_and_counts_the_rest
        column = columns(%w[done], 2).first

        assert_equal %w[P1 P2], ids(column["shown"])
        assert_equal 1, column["more"]
    end

    def test_an_opened_column_shows_everything
        column = columns(%w[done], 2, "done").first

        assert_equal 3, column["shown"].length
        assert_equal 0, column["more"]
        assert column["open"]
    end
end
