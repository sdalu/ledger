# frozen_string_literal: true

require "test_helper"
require_relative "support/asks_fixture"
require_relative "support/threads_page"

# The asks on the threads page: each a node under its item, with the
# state words of a thread and its unread flag, and the rows of the
# Answers view, settled first and oldest first, each ending with the
# other unread ones by title.
class ThreadsAsksTest < ViewerTest
    include ThreadsPageSupport

    def setup
        super
        AsksFixture.build(@journal, @ledger)
    end

    def nodes = document["nodes"].to_h { [it["id"], it] }

    def asks = document["asks"]

    def test_an_ask_hangs_under_its_item
        found = nodes

        parents = %w[U1 U2 U3 U4 U5 U6 U7].map { found[it]["parent"] }

        assert_equal %w[P2 P6 P6 O1 G2 G1 G2], parents
        assert_includes found["P2"]["children"], "U1"
        assert_equal "ask", found["U1"]["kind"]
    end

    def test_an_ask_has_the_state_words_of_a_thread
        states = nodes.slice(*%w[U1 U2 U3 U4 U5 U6 U7])
                      .transform_values { it["state"] }

        assert_equal({ "U1" => "waiting", "U2" => "done", "U3" => "waiting",
                       "U4" => "live", "U5" => "dropped",
                       "U6" => "waiting", "U7" => "live" }, states)
    end

    def test_an_ask_asked_and_not_answered_is_the_sessions_turn
        found = nodes

        assert_equal "the session's turn", found["U4"]["reason"]
        assert_equal "answer unread", found["U1"]["reason"]
    end

    def test_only_an_answer_unread_counts_among_the_waiting_ones
        waiting = nodes.values.select do |node|
            node["kind"] == "ask" && node["state"] == "waiting"
        end

        assert_equal %w[U1 U3 U6], waiting.map { it["id"] }.sort
    end

    def test_the_legend_says_what_live_and_waiting_mean_for_an_ask
        html = page

        assert_includes html, "an ask asked and not answered is the " \
                              "session&#x27;s turn"
        assert_includes html, "an ask waits only as an answer unread"
    end

    def test_only_an_answer_filed_and_not_read_is_unread
        found = nodes

        unread = found.values_at(*%w[U1 U2 U3 U4 U5 U6 U7])
                      .select { it["unread"] }

        assert_equal(%w[U1 U3 U6], unread.map { it["id"] })
    end

    # U6 sits under no item, so under the first goal, which is done.
    def test_the_answers_are_settled_first_then_oldest_first
        assert_equal(%w[U2 U3 U5 U6 U1 U4 U7], asks.map { it["id"] })
        assert_equal([true, true, true, true, false, false, false],
                     asks.map { it["settled"] })
    end

    def test_each_row_ends_with_the_other_unread_ones_by_title
        by = asks.to_h { [it["id"], it["also"]] }

        assert_equal [["U3", "Is the map readable?"],
                      ["U6", "Keep the page offline?"]], by["U1"]
        assert_equal [["U1", "How do the tabs work?"],
                      ["U6", "Keep the page offline?"]], by["U3"]
        assert_equal [["U1", "How do the tabs work?"],
                      ["U3", "Is the map readable?"],
                      ["U6", "Keep the page offline?"]], by["U2"]
    end

    def test_a_row_carries_the_full_answer_and_the_words_asked
        row = asks.find { it["id"] == "U2" }

        assert_equal "The h key.\nIt returns.", row["answer"]
        assert_equal "which key goes back to where I am", row["quote"]
        assert_equal ["P6", "the verified one"],
                     row.values_at("thread", "thread_title")
        assert_equal "read", row["state"]
    end

    def test_a_replaced_ask_names_the_one_that_replaced_it
        row = asks.find { it["id"] == "U5" }

        assert_equal "superseded", row["state"]
        assert_equal "U7", row["superseded_by"]
        refute row["unread"]
    end

    def test_a_mark_read_sent_and_not_filed_is_shown_as_sent
        @signed ||= sign_in
        say([%w[ref U1]])
        row = asks.find { it["id"] == "U1" }

        assert row["sent"]
        assert row["unread"]
        refute asks.find { it["id"] == "U3" }["sent"]
    end

    def test_the_tab_is_not_marked_coming_and_holds_the_unread_count
        html = page

        refute_includes html, "is-coming"
        assert_includes html, "data-unread-count"
        assert_includes html, 'data-say="/l/'
    end
end
