# frozen_string_literal: true

require_relative "threads_life_case"

# The events of a thread's life, written once a write has committed
# (ThreadsLife): parked, resumed (by hand, by a trigger, by a return
# point), done, dropped.
class ThreadsLifeTest < ThreadsLifeCase
    def test_a_piece_entering_deferred_is_parked
        new_piece(status: "deferred", until: "date 2026-12-30")

        assert_equal [["threads.parked", "P1", "until date 2026-12-30"]], rows
    end

    def test_a_piece_leaving_deferred_by_a_write_alone_is_resumed_by_hand
        new_piece(status: "deferred", until: "date 2026-12-30")
        rows
        status(1, "planned", until: nil)

        assert_equal [["threads.resumed-by-hand", "P1", "now planned"]], rows
    end

    def test_a_piece_leaving_deferred_with_its_trigger_picked_is_resumed_by_it
        new_piece(status: "deferred", until: "state P2 verified")
        new_piece
        arm("P1", trigger: "state P2 verified")
        status(2, "verified", verified_by: "me", evidence: "ok")
        rows
        status(1, "planned", until: nil)

        assert_equal [["threads.resumed-trigger", "P1", "now planned"]], rows
    end

    def test_a_piece_leaving_deferred_after_a_child_ended_took_its_return_point
        new_piece(status: "deferred", until: "date 2026-12-30")
        new_piece
        arm("P1", return_point: "back to the gate")
        arm("P2", parent: "P1")
        status(2, "verified", verified_by: "me", evidence: "ok")
        rows
        status(1, "planned", until: nil)

        assert_equal [["threads.resumed-return-point", "P1", "now planned"],
                      ["return-points.taken", "P1", "after P2"]], rows
    end

    def test_a_piece_dropped_from_deferred_is_dropped_not_resumed
        new_piece(status: "deferred", until: "date 2026-12-30")
        rows
        status(1, "dropped", until: nil)

        assert_equal [["threads.dropped", "P1", "dropped"]], rows
    end

    def test_a_piece_verified_or_kept_is_done
        new_piece
        new_piece
        status(1, "verified", verified_by: "me", evidence: "ok")
        status(2, "kept", kept_reason: "the reason", model: nil, effort: nil)

        assert_equal [["threads.done", "P1", "verified"],
                      ["threads.done", "P2", "kept"]], rows
    end

    def test_a_piece_obsolete_is_dropped
        new_piece
        new_piece
        status(1, "obsolete", obsoleted_by_id: db[:pieces].where(n: 2).get(:id))

        assert_equal [["threads.dropped", "P1", "obsolete"]], rows
    end

    def test_a_goal_marked_done_is_done
        new_piece(status: "verified", evidence: "ok", verified_by: "me")
        rows
        ok("goal", BETA, "G1", "--done", "P1")

        assert_equal [["threads.done", nil, "ref G1"]], rows
    end

    def test_a_question_closed_is_done
        beta do |change|
            change.insert(:questions, n: change.next_id("O"), title: "Which",
                                      detail: "Which one?")
        end
        beta { |change| change.update(:questions, 1, closed_at: @clock) }

        assert_equal [["threads.done", "O1", nil]], rows
    end

    def test_a_write_that_changes_no_status_writes_no_event
        new_piece
        rows
        touch(1)

        assert_empty rows
    end

    def test_a_dry_run_writes_no_event
        ok("piece", BETA, "new", "--title", "Calendar priority range",
           "--route", "haiku, effort: low", "--dry-run")

        assert_empty rows
    end

    def test_no_event_is_written_inside_a_transaction_of_the_caller
        @journal.transaction { new_piece(status: "deferred", until: "x") }

        assert_empty rows
    end
end
