# frozen_string_literal: true

require_relative "under_case"

# What `under` and `new --under` refuse, and leave unwritten.
class UnderRefusedTest < UnderCase
    def test_nothing_to_do_is_refused
        assert_refused("under", BETA, "nothing to do")
    end

    def test_the_ledger_itself_is_refused
        assert_refused("under", BETA, BETA, "a ledger is not under itself")
        assert_refused("under", BETA, "--related", "L#{@beta}",
                       "a ledger is not related to itself")
    end

    def test_a_loop_is_refused
        ok("under", GAMMA, BETA)
        ok("under", DELTA, GAMMA)

        assert_refused("under", BETA, DELTA, "would make a loop")
        assert_refused("under", BETA, GAMMA, "would make a loop")
    end

    def test_a_closed_parent_is_refused
        close_ledger(GAMMA)

        assert_refused("under", BETA, "L#{@gamma}", "is closed")
        assert_refused("under", BETA, GAMMA, "no live ledger at #{GAMMA}")
        assert_refused("under", BETA, "--related", "L#{@gamma}", "is closed")
    end

    def test_a_done_goal_is_refused
        ok("goal", GAMMA, "G1", "--done", "it is built")

        assert_refused("under", BETA, "#{GAMMA}:G1", "G1 of L#{@gamma}")
    end

    def test_a_goal_that_is_not_there_is_refused
        assert_refused("under", BETA, "#{GAMMA}:G7", "has no G7")
    end

    def test_a_ledger_that_is_not_there_is_refused
        assert_refused("under", BETA, "L99", "no ledger L99")
        assert_refused("under", BETA, "/work/nope/LEDGER.md",
                       "no live ledger at /work/nope/LEDGER.md")
        assert_refused("under", BETA, "/work/nope", "not a ledger address")
    end

    def test_none_with_no_parent_is_refused
        assert_refused("under", BETA, "none", "has no parent")
    end

    def test_a_link_already_there_is_refused_from_either_end
        ok("under", BETA, "--related", GAMMA)

        assert_refused("under", BETA, "--related", GAMMA, "already related")
        assert_refused("under", GAMMA, "--related", BETA, "already related")
        assert_refused("under", DELTA, "--unrelated", BETA, "is not related")
    end

    def test_new_under_a_parent_refused_makes_no_ledger
        before = db[:ledgers].count
        code, _, err = cli("new", "/work/zeta/LEDGER.md", *GOAL, "--under",
                           "L99")

        assert_equal 2, code
        assert_includes err, "no ledger L99"
        assert_equal before, db[:ledgers].count
    end

    def test_new_under_a_closed_ledger_is_refused
        close_ledger(GAMMA)
        code, _, err = cli("new", "/work/zeta/LEDGER.md", *GOAL, "--under",
                           "L#{@gamma}")

        assert_equal 2, code
        assert_includes err, "is closed"
    end
end
