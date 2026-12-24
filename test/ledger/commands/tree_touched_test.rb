# frozen_string_literal: true

require_relative "tree_case"

# The time an item was last written: set by every write of it or of a row
# hanging from it, left by the write of another item.
class TreeTouchedTest < TreeCase
    def setup
        super
        piece_new("outer", "--next", "build it")
        piece_new("inner", "--next", "build the part")
    end

    def touched(n) = tree_row("P", row_id(:pieces, n))[:touched_at]

    def test_an_item_is_marked_written_by_every_write_of_it
        before = touched(1)
        ok("piece", BETA, "P1", "--title", "outer, renamed")

        assert_equal last_event[:at], touched(1)
        assert_operator touched(1), :>=, before
    end

    def test_a_write_of_what_hangs_from_a_piece_marks_the_piece
        ok("piece", BETA, "P1", "--awaits", "other (your go)", "--problem",
           "x", "--risk", "2/10 — a click", "--plan", "go on")

        assert_equal last_event[:at], touched(1)
    end

    def test_a_write_of_another_item_leaves_this_one
        before = touched(1)
        sleep 0.01
        ok("piece", BETA, "P2", "--title", "inner, renamed")

        assert_equal before, touched(1)
        assert_equal last_event[:at], touched(2)
    end

    def test_undo_puts_the_mark_back_with_the_rest
        before = touched(1)
        sleep 0.01
        ok("piece", BETA, "P1", "--title", "outer, renamed")
        ok("undo", BETA)

        assert_equal before, touched(1)
    end

    def test_a_noticed_line_is_marked_when_it_is_written
        ok("noticed", BETA, "a line")

        assert_equal last_event[:at], tree_row("Z", 1)[:touched_at]
    end
end
