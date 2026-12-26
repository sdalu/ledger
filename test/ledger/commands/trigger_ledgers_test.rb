# frozen_string_literal: true

require_relative "trigger_case"

# Triggers on another ledger: `state LEDGER:P<n> STATE` and `ledger LEDGER
# closed`, kept with the ledger as `L<id>`, refused for a ledger or an item
# that is not there, and fired from the other ledger's events.
class TriggerLedgersTest < TriggerCase
    GAMMA = "/work/gamma/LEDGER.md"

    def setup
        super
        ok("new", GAMMA, *GOAL)
        @gamma = db[:ledgers].where(place: "/work/gamma").get(:id)
        ok("piece", GAMMA, "new", "--title", "far piece", *ROUTE)
    end

    def trigger_text = tree_row("P", row_id(:pieces, 1))[:trigger]

    # P1 parked on SPEC is refused, with MESSAGE, and holds no trigger.
    def refused(spec, message)
        code, _, err = cli("piece", BETA, "P1", *PARKED, "--trigger", spec)

        assert_equal 2, code, err
        assert_includes err, message
        assert_nil trigger_text
    end

    def finish_gamma
        ok("criterion", GAMMA, "D1", "--met", "seen")
        ok("piece", GAMMA, "P1", "--status", "dropped")
        ok("close", GAMMA)
    end

    def test_a_piece_of_another_ledger_by_id_is_kept_as_it_is
        park("state L#{@gamma}:P1 dropped")

        assert_equal "state L#{@gamma}:P1 dropped", trigger_text
        assert_equal :armed, state
    end

    def test_a_piece_of_another_ledger_by_address_is_kept_by_id
        park("state #{GAMMA}:P1 dropped")

        assert_equal "state L#{@gamma}:P1 dropped", trigger_text
    end

    def test_this_ledger_named_is_kept_bare
        park("state L#{@beta}:P2 dropped")

        assert_equal "state P2 dropped", trigger_text
    end

    def test_it_fires_when_the_other_ledgers_piece_reaches_the_state
        park("state #{GAMMA}:P1 dropped")
        ok("piece", BETA, "P2", "--status", "dropped")

        assert_equal :armed, state
        ok("piece", GAMMA, "P1", "--status", "dropped")

        assert_equal :fired, state
        assert_equal db[:events].order(:id).last[:at], entry.fired_at
    end

    def test_the_other_ledgers_question_answered_fires_it
        ok("ask", GAMMA, "Which palette?", "--title", "Palette", "--problem",
           "colours clash", "--risk", "2/10 — a redraw", "--no-picture", "x")
        park("state L#{@gamma}:O1 answered")
        ok("answer", GAMMA, "O1", "--decision", "the warm one", "--date",
           "2026-11-20")

        assert_equal :fired, state
    end

    def test_a_state_reached_before_arming_does_not_count
        ok("piece", GAMMA, "P1", "--status", "dropped")

        refused("state L#{@gamma}:P1 dropped", "already there")
    end

    def test_a_ledger_closing_fires_it
        park("ledger #{GAMMA} closed")

        assert_equal "ledger L#{@gamma} closed", trigger_text
        assert_equal :armed, state
        finish_gamma

        assert_equal :fired, state
        assert_equal db[:ledgers].where(id: @gamma).get(:closed_at),
                     entry.fired_at
    end

    def test_a_ledger_by_id_is_taken
        park("ledger L#{@gamma} closed")

        assert_equal "ledger L#{@gamma} closed", trigger_text
    end

    def test_a_ledger_that_is_not_there_is_refused
        refused("ledger L99 closed", "no ledger L99")
        refused("ledger /work/nope/LEDGER.md closed",
                "no live ledger at /work/nope/LEDGER.md")
        refused("state L99:P1 dropped", "no ledger L99")
        refused("state L#{@gamma}:P9 dropped", "no P9 in #{GAMMA}")
    end

    def test_a_ledger_waiting_for_itself_or_already_closed_is_refused
        refused("ledger L#{@beta} closed", "its own close")
        finish_gamma

        refused("ledger L#{@gamma} closed", "closed already")
        refused("state L#{@gamma}:P1 dropped", "is closed")
    end

    def test_a_piece_state_unknown_to_pieces_is_refused_for_another_ledger
        refused("state L#{@gamma}:P1 answered", "is not a trigger")
    end
end
