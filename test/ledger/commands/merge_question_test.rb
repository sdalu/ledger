# frozen_string_literal: true

require_relative "merge_case"

# `merge` of a question: closed as answered by the target, what is under
# it moved, one write.
class MergeQuestionTest < MergeCase
    def test_a_question_is_closed_as_answered_by_the_target
        out = ok("merge", BETA, "O2", "--into", "O1")

        assert_equal "merged: O2 into O1", out.lines.first.chomp
        refute_nil db[:questions].where(n: 2).get(:closed_at)
        assert_nil db[:questions].where(n: 1).get(:closed_at)
    end

    def test_the_decision_answers_the_question
        ok("merge", BETA, "O2", "--into", "O1")

        assert_equal ["O2: merged into O1", "me", "O2"],
                     db[:decisions].first.values_at(:body, :by, :subject)
        assert_equal %w[answers X O],
                     db[:links].where(kind: "answers").first
                               .values_at(:kind, :from_kind, :to_kind)
    end

    def test_the_items_under_a_question_move_to_the_target
        ok("ask", BETA, "O2", "--next", "answer it")
        ok("piece", BETA, "P3", "--parent", "O2")
        ok("user-ask", BETA, "Which one", "--quote", "which", "--under", "O2")
        ok("merge", BETA, "O2", "--into", "O1")

        assert_equal "O1", under("P3")
        assert_equal [row_id(:questions, 1)],
                     db[:asks].where(under_kind: "O").select_map(:under_id)
    end

    def test_a_question_merge_is_one_write_and_undo_restores_it
        before = snapshot
        count = events
        ok("merge", BETA, "O2", "--into", "O1")

        assert_equal count + 1, events
        ok("undo", BETA)

        assert_equal before, snapshot
        assert_equal 0, db[:decisions].count
    end
end
