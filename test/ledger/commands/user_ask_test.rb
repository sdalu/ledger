# frozen_string_literal: true

require_relative "user_ask_case"

# `user-ask`: an ask of the user's filed under an item, answered, acted
# on and superseded, and the refusals of each move.
class UserAskTest < UserAskCase
    def test_an_ask_is_filed_with_its_id_title_and_state
        out = file

        assert_equal "U1\nU1 Close the workplace ledger — asked\n",
                     out.lines.first(2).join
        row = asks.first
        assert_equal ["Close the workplace ledger", "close it and tell me",
                      "asked", nil, nil],
                     row.values_at(:title, :quote, :state, :under_kind,
                                   :answer)
        assert_equal "user-ask", last_event[:command]
    end

    def test_the_counter_gives_each_ask_the_next_id
        file("one")
        file("two")

        assert_equal [1, 2], column(:n)
        assert_equal 2, db[:counters].where(ledger_id: @beta, kind: "U")
                                     .get(:last)
    end

    def test_an_ask_sits_under_a_piece_a_question_or_a_goal
        ok("ask", BETA, "which file?", "--title", "Pick the file",
           "--problem", "one file", "--risk", "2/10 — a file",
           "--choices", "A = one; none | B = two; none",
           "--recommend", "A, it is short", "--no-picture", "words")
        %w[P1 O1 G1].each { file("under #{it}", "--under", it) }

        assert_equal %w[P O G], column(:under_kind)
        assert_equal [1, 1, 1], column(:under_id)
    end

    def test_an_item_that_is_not_there_is_refused
        assert_refused("user-ask", BETA, "x", "--quote", "q", "--under", "P9",
                       "--under P9: no such item")
        assert_refused("user-ask", BETA, "x", "--quote", "q", "--under", "D1",
                       "--under takes P<n>, O<n> or G<n>")
    end

    def test_a_quote_is_needed
        assert_refused("user-ask", BETA, "x", "--quote is required")
        assert_refused("user-ask", BETA, "x", "--quote", " ",
                       "--quote is empty")
    end

    def test_an_ask_is_answered_once
        file
        out = ok("user-ask", BETA, "U1", "--answer", "It is closed.\nDone.")

        assert_includes out, "U1 Close the workplace ledger — answered"
        row = asks.first
        assert_equal ["answered", "It is closed.\nDone."],
                     row.values_at(:state, :answer)
        refute_nil row[:answered_at]
        assert_refused("user-ask", BETA, "U1", "--answer", "again",
                       "U1 is answered, so it cannot be answered")
    end

    def test_an_empty_answer_is_refused
        file
        assert_refused("user-ask", BETA, "U1", "--answer", " ",
                       "--answer is empty")
    end

    def test_an_ask_is_acted_on_after_its_answer_only
        file
        assert_refused("user-ask", BETA, "U1", "--acted",
                       "U1 is asked, so it cannot be acted on")
        ok("user-ask", BETA, "U1", "--answer", "text")
        ok("user-ask", BETA, "U1", "--acted")

        assert_equal "acted-on", asks.first[:state]
        refute_nil asks.first[:acted_at]
    end

    def test_an_ask_is_superseded_by_another_and_kept
        file("first")
        file("a different second ask")
        out = ok("user-ask", BETA, "U1", "--by", "U2")

        assert_includes out, "U1 first — superseded"
        assert_equal %w[superseded asked], column(:state)
        assert_equal [asks.last[:id], nil], column(:superseded_by)
        assert_refused("user-ask", BETA, "U1", "--by", "U2",
                       "U1 is superseded, so it cannot be superseded")
    end

    def test_an_ask_cannot_replace_itself_or_an_unknown_one
        file
        assert_refused("user-ask", BETA, "U1", "--by", "U1",
                       "U1 cannot replace itself")
        assert_refused("user-ask", BETA, "U1", "--by", "U7",
                       "U7 is no ask of this ledger")
    end

    def test_one_move_is_given_at_a_time
        file
        one = "U1 takes one of --answer, --read, --acted or --by"
        assert_refused("user-ask", BETA, "U1", one)
        assert_refused("user-ask", BETA, "U1", "--answer", "a", "--acted", one)
        assert_refused("user-ask", BETA, "new one", "--quote", "q", "--acted",
                       "--acted is for an ask U<n>, not a new one")
        assert_refused("user-ask", BETA, "U1", "--answer", "a", "--new",
                       "--new is for a new ask")
    end

    def test_an_undo_takes_a_filed_ask_back
        file
        ok("undo", BETA)

        assert_empty asks
    end
end
