# frozen_string_literal: true

require_relative "user_ask_case"

# `user-ask --not-an-ask`: a sentence of the user's marked as no ask is
# an outcome row of the session and writes no ledger.
class UserAskMarkingTest < UserAskCase
    def test_a_mark_is_an_outcome_row_and_writes_no_ledger
        events = db[:events].count
        out = ok("user-ask", BETA, "--not-an-ask", "can you hear me?")

        assert_equal "not an ask: can you hear me?\n", out
        assert_equal events, db[:events].count
        assert_equal [], asks
        assert_equal [["asks.marked-not-ask", "can you hear me?"]],
                     db[:outcomes].where(kind: "threads")
                                  .select_map(%i[rule detail])
    end

    def test_a_dry_run_records_nothing
        ok("user-ask", BETA, "--not-an-ask", "can you hear me?", "--dry-run")

        assert_empty threads_rows
    end

    def test_a_mark_stands_alone
        assert_refused("user-ask", BETA, "U1", "--not-an-ask", "x quote",
                       "--not-an-ask takes no title or U<n>")
        assert_refused("user-ask", BETA, "--not-an-ask", "x quote", "--read",
                       "--not-an-ask stands alone")
        assert_refused("user-ask", BETA, "--not-an-ask", " ",
                       "the quote is empty")
    end

    def test_no_title_and_no_mark_is_a_usage_error
        assert_refused("user-ask", BETA, "usage: ledger user-ask")
    end
end
