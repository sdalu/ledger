# frozen_string_literal: true

require_relative "runner_test"

# prepares-waits: an open question prepared by a piece (`--by`, a
# pending picture) that is held on that very question.
class PreparesWaitsChecksTest < CheckCase
    HOLD = "waits on the user's answer to O1"
    LINE = "O1 is prepared by P1, which is held on O1 (\"#{HOLD}\"): have " \
           "P1 build it, `ledger piece PATH P1 --builds O1` then `ledger " \
           "ask PATH O1 --by none`".freeze

    def test_a_question_by_a_piece_held_on_it_fails
        question(by_id: piece(hold: HOLD))

        assert_fails "prepares-waits", LINE
    end

    def test_a_pending_picture_counts_as_preparing
        id = question
        @rows.insert(:question_pictures, question_id: id, position: 0,
                                         pending_id: piece(hold: HOLD))

        assert_fails "prepares-waits", LINE
    end

    def test_a_hold_on_another_question_or_a_piece_passes
        by = piece(hold: "waits on the user's answer to O2")
        question(by_id: by)
        update(:pieces, by, hold: "waits on P2")

        assert_passes "prepares-waits"
    end

    def test_a_question_built_not_prepared_passes
        question(built_by_id: piece(hold: HOLD))

        assert_passes "prepares-waits"
    end

    def test_an_answered_question_or_a_piece_no_longer_planned_passes
        by = piece(hold: HOLD)
        id = question(by_id: by)
        update(:questions, id, closed_at: 1)

        assert_passes "prepares-waits"
        update(:questions, id, closed_at: nil)
        update(:pieces, by, status: "dropped", hold: nil)

        assert_passes "prepares-waits"
    end
end
