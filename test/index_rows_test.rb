# frozen_string_literal: true

require "test_helper"
require_relative "support/index_fixture"

# What a row of the index says: the six states in words and glyphs, the
# live goals as child rows, the title the ledger is named by.
class IndexRowsTest < ViewerTest
    include IndexFixture

    def setup
        super
        @journal.transaction { world }
        @row = row(page, @thesis)
    end

    def test_a_row_says_what_it_owes_in_the_states
        ["◆ 1 waiting", "● 1 open", "‖ 1 parked"].each do |said|
            assert_includes @row, said
        end
    end

    # A state that is zero is not said.
    def test_a_state_at_zero_is_left_out
        refute_includes @row, "fired"
        refute_includes @row, "flagged"
    end

    def test_the_oldest_wait_is_said_with_its_age
        assert_match(/◆ 1 waiting<span class="old"> · oldest <span data-age>/,
                     @row)
    end

    def test_a_ledger_with_nothing_owed_says_so
        alpha = row(last_response.body, Fixture.alpha(@dir))

        assert_includes alpha, "nothing waits on you"
        refute_includes alpha, "◆"
    end

    def test_the_next_step_is_the_ledgers_own_where_it_holds_one
        assert_includes @row, "→ write the outline"
        refute_includes @row.split("<h4>").first, "derived"
    end

    def test_a_derived_next_step_says_it_is_derived
        figures = row(last_response.body, @figures)

        assert_includes figures, "→ wait for P1, with the session: Draw"
        assert_includes figures, "derived: the ledger holds no next step"
    end

    def test_live_goals_are_child_rows_with_their_titles
        goals = @row.scan(%r{<li class="ix-goal">.*?</li>}m)

        assert_equal 2, goals.length
        assert_includes goals.first, "Write the thesis"
        assert_includes goals.first, "live since 2026-11-19"
        assert_includes goals.last, "Prepare the defence"
    end

    # The ledger's own words for itself: the first live goal.
    def test_the_row_is_named_by_its_first_live_goal
        assert_includes @row,
                        '<span class="goal-title">Write the thesis · ' \
                        "+1 live goal</span>"
    end

    def test_a_done_goal_is_never_the_title
        ledger("goal", @thesis, "G1", "--done", "all of it kept")
        row = row(page, @thesis)

        assert_includes row,
                        '<span class="goal-title">Prepare the defence</span>'
        refute_includes row, "+1 live goal"
    end

    def test_a_ledger_with_no_live_goal_says_so
        ledger("goal", @thesis, "G1", "--done", "all of it kept")
        ledger("goal", @thesis, "G2", "--done", "and the rest")

        assert_includes row(page, @thesis), "no live goal"
    end

    # B2: the counts of a goal come from the parents the ledger holds, and
    # what no parent places is counted on the ledger's row.
    def test_a_goal_row_counts_what_sits_under_it
        ledger("piece", @thesis, "P1", "--status", "verified",
               "--verified-by", "me", "--evidence", "seen")
        first = row(page, @thesis).scan(%r{<li class="ix-goal">.*?</li>}m).first

        assert_includes first, "1/1 verified"
        assert_includes first, "0/1 criteria"
    end

    def test_the_ledger_row_counts_what_no_goal_holds
        assert_includes @row, "2 not placed"
    end

    def test_every_entry_is_a_link_to_its_item_on_the_ledger_page
        lid = lid(@thesis)

        assert_includes @row, %(href="/l/#{lid}#outline/P1")
        assert_includes @row, %(href="/l/#{lid}#outline/G1")
        assert_includes @row, %(data-lid="#{lid}" data-item="G1")
    end
end
