# frozen_string_literal: true

require_relative "tree_case"

# The next step and the return point on each kind of item, and the
# commands that take them.
class TreeFieldsTest < TreeCase
    def test_a_piece_takes_a_next_step_and_a_return_point
        piece_new("first", "--next", "run the gate", "--return", "back at G1")
        text = ok("show", BETA, "P1")

        assert_includes text, "next-step: run the gate\n"
        assert_includes text, "return-point: back at G1\n"
    end

    def test_an_empty_value_clears_the_field
        piece_new("first", "--next", "run the gate")
        ok("piece", BETA, "P1", "--next", "")

        refute_includes ok("show", BETA, "P1"), "next-step"
        assert_nil tree_row("P", row_id(:pieces, 1))[:next_step]
    end

    def test_a_field_alone_writes_nothing_else_of_the_piece
        piece_new("first")
        before = db[:pieces].first
        ok("piece", BETA, "P1", "--return", "come back")

        assert_equal before, db[:pieces].first
    end

    def test_a_next_step_holds_no_line_break
        piece_new("first")

        assert_refused("piece", BETA, "P1", "--next", "a\nb", "line break")
    end

    def test_a_goal_takes_its_fields_beside_a_mark
        ok("goal", BETA, "G1", "--next", "one", "--return", "two")
        row = tree_row("G", row_id(:goals, 1))

        assert_equal %w[one two], row.values_at(:next_step, :return_point)
        assert_includes ok("show", BETA, "G1"), "next-step: one\n"
    end

    def test_a_noticed_line_takes_them_as_an_item
        out = ok("noticed", BETA, "the header wraps", "--next", "measure it",
                 "--return", "G1")

        assert_equal "Z1", out.lines.first.chomp
        assert_includes ok("show", BETA, "Z1"), "next-step: measure it\n"
        ok("edit", BETA, "Z1", "--return", "elsewhere")

        assert_equal "elsewhere", tree_row("Z", 1)[:return_point]
    end

    def test_a_noticed_line_is_keyed_by_its_row_id
        ok("noticed", BETA, "one")
        ok("noticed", BETA, "two")

        assert_equal [1, 2],
                     db[:tree].where(item_kind: "Z").select_map(:item_id)
    end

    def test_edit_takes_the_fields_of_a_noticed_line_only
        ok("fact", BETA, "a fact — README.md")

        assert_refused("edit", BETA, "F1", "--text", "reworded", "--next", "x",
                       "are for goals, pieces, questions, asks and noticed")
    end

    def test_a_question_takes_them_new_and_open
        ok("ask", BETA, "which?", "--title", "Which", "--problem", "two ways",
           "--risk", "2/10 — a click", "--recommend", "A, short",
           "--choices", "A = one; none | B = two; none",
           "--no-picture", "words", "--next", "pick one")
        ok("ask", BETA, "O1", "--return", "G1")

        assert_equal ["pick one", "G1"],
                     tree_row("O", 1).values_at(:next_step, :return_point)
    end

    def test_an_ask_of_the_user_takes_them_but_no_parent
        ok("user-ask", BETA, "an ask", "--quote", "q", "--next", "answer it")
        ok("user-ask", BETA, "U1", "--return", "G1")

        assert_equal ["answer it", "G1"],
                     tree_row("U", 1).values_at(:next_step, :return_point)
        assert_refused("user-ask", BETA, "U1", "--parent", "G1", "--parent")
    end
end
