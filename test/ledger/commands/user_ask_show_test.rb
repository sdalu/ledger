# frozen_string_literal: true

require_relative "user_ask_case"

# What `show` and its JSON say of the asks, the events each change
# records, and the codes check's knowledge of `U`.
class UserAskShowTest < UserAskCase
    def test_show_lists_the_open_asks_under_their_item
        four_asks
        text = ok("show", BETA)

        assert_includes text, "  - U1 on the piece — asked\n"
        assert_includes text, "> build the thing now\n  - U2 on the goal"
        assert_includes text, "Asks:\n- U3 under nothing — asked\n"
        refute_includes text, "U4"
    end

    # U1 on a piece, U2 on a goal, U3 on none, U4 acted on.
    def four_asks
        file("on the piece", "--under", "P1")
        file("on the goal", "--under", "G1")
        file("under nothing")
        file("settled one", "--under", "P1")
        ok("user-ask", BETA, "U4", "--answer", "a")
        ok("user-ask", BETA, "U4", "--acted")
    end

    def test_show_json_carries_every_ask
        file("on the piece", "--under", "P1")
        ok("user-ask", BETA, "U1", "--answer", "an answer")
        ask = JSON.parse(ok("show", BETA, "--json"))["asks"].first

        assert_equal ["U1", "on the piece", "answered", "P1", "an answer"],
                     ask.values_at("id", "title", "state", "under", "answer")
        assert_equal "close it and tell me", ask["quote"]
        assert_nil ask["read_at"]
    end

    def test_show_names_one_ask
        file("on the piece", "--under", "P1")

        assert_includes ok("show", BETA, "U1", "--json"),
                        '"title":"on the piece"'
    end

    def test_each_change_records_a_threads_event
        file("on the piece", "--under", "P1")
        ok("user-ask", BETA, "U1", "--answer", "a")
        ok("user-ask", BETA, "U1", "--acted")
        file("other", "--under", "G1")
        ok("user-ask", BETA, "U1", "--by", "U2")

        assert_equal [["asks.captured", "P1", "U1"],
                      ["asks.answered", "P1", "U1"],
                      ["asks.acted-on", "P1", "U1"],
                      ["asks.captured", nil, "U2"],
                      ["asks.superseded", "P1", "U1"]], threads_rows
    end

    def test_a_dry_run_writes_nothing_and_records_nothing
        before = state
        out = ok("user-ask", BETA, "x", "--quote", "q", "--dry-run")

        assert_includes out, "dry run: nothing written"
        assert_equal before, state
        assert_empty threads_rows
    end

    def test_a_code_u_in_a_text_is_no_foreign_code
        file
        ok("noticed", BETA, "see U1 for the user's words")
        derive = Ledger::Derive.read(db, snapshot)

        assert_equal [], Ledger::Checks::Codes.problems(derive)
    end
end
