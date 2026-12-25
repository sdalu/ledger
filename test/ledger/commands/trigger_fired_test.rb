# frozen_string_literal: true

require_relative "trigger_case"

# When a trigger has fired, derived from the journal at each read, one
# test for each kind.
class TriggerFiredTest < TriggerCase
    def test_a_trigger_is_armed_until_what_it_names_happens
        park("commit")

        assert_equal :armed, state
        assert_nil entry.fired_at
    end

    def test_a_piece_reaching_the_state
        park("state P2 dropped")
        assert_equal :armed, state
        ok("piece", BETA, "P2", "--status", "dropped")

        assert_equal :fired, state
        assert_equal db[:events].order(:id).last[:at], entry.fired_at
    end

    def test_a_question_answered
        ok("ask", BETA, "Which palette?", "--title", "Palette", "--problem",
           "colours clash", "--risk", "2/10 — a redraw", "--no-picture", "x")
        park("state O1 answered")

        assert_equal :armed, state
        ok("answer", BETA, "O1", "--decision", "the warm one", "--date",
           "2026-11-20")

        assert_equal :fired, state
    end

    def test_a_commit_recorded_on_a_piece
        park("commit")
        commit(row_id(:pieces, 2))

        assert_equal :fired, state
    end

    def test_a_commit_recorded_before_arming_does_not_count
        commit(row_id(:pieces, 2))
        park("commit")

        assert_equal :armed, state
    end

    def test_a_peers_write_in_the_ledger
        park("peer abc-123")
        with_session("other") { ok("noticed", BETA, "a line") }

        assert_equal :armed, state
        with_session("abc-123") { ok("noticed", BETA, "another line") }

        assert_equal :fired, state
    end

    def test_a_session_seen_in_the_place_but_not_the_one_that_armed_it
        with_session("mine") { park("session /work/other") }
        seen("mine", "/work/other")

        assert_equal :armed, state
        seen("elsewhere", "/work/else")
        seen("under", "/work/other/sub")

        assert_equal :fired, state
        assert_equal db[:sessions].where(session_id: "under").get(:at),
                     entry.fired_at
    end

    def test_a_place_is_matched_by_directory_not_by_prefix
        park("session /work/other")
        seen("near", "/work/others")

        assert_equal :armed, state
    end

    def test_a_date_fires_at_local_midnight
        park("date 2999-01-02")
        midnight = Time.new(2999, 1, 2).to_i * 1000

        assert_equal :armed, state(now: midnight - 1)
        assert_equal :fired, state(now: midnight)
        assert_equal midnight, entry(now: midnight).fired_at
    end

    def test_arming_again_starts_over
        park("commit")
        commit(row_id(:pieces, 2))
        ok("piece", BETA, "P1", "--trigger", "peer p")

        assert_equal :armed, state
        assert_equal "peer p", entry.spec.text
    end
end
