# frozen_string_literal: true

require_relative "threads_life_case"

# The return points taken or ignored (ReturnPoints), written with the
# write that finds them.
class ThreadsReturnPointsTest < ThreadsLifeCase
    def test_a_return_point_written_without_an_ended_child_is_not_taken
        new_piece
        arm("P1", return_point: "back to the gate")
        touch(1)

        assert_empty points
    end

    def test_a_return_point_is_taken_when_its_item_is_written_after_a_child
        new_piece
        new_piece
        arm("P1", return_point: "back to the gate")
        arm("P2", parent: "P1")
        status(2, "verified", verified_by: "me", evidence: "ok")
        rows
        touch(1)

        assert_equal [["return-points.taken", "P1", "after P2"]], rows
    end

    # P1 with a return point and a child P2 that ended.
    def child_ended
        new_piece
        new_piece
        arm("P1", return_point: "back to the gate")
        arm("P2", parent: "P1")
        status(2, "verified", verified_by: "me", evidence: "ok")
        rows
    end

    def test_a_return_point_unwritten_a_day_after_a_child_ended_is_ignored_once
        child_ended
        @clock += DAY
        new_piece
        new_piece

        assert_equal [["return-points.ignored", "P1", "after P2"]],
                     points
    end

    def test_a_return_point_not_yet_a_day_old_is_not_ignored
        new_piece
        new_piece
        arm("P1", return_point: "back to the gate")
        arm("P2", parent: "P1")
        status(2, "verified", verified_by: "me", evidence: "ok")
        rows
        @clock += DAY - (10 * 60_000)
        new_piece

        assert_empty points
    end
end
