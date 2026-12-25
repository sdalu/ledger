# frozen_string_literal: true

require_relative "thread_flags_case"

# duplicate-goal: two live ledgers at one place whose goals match.
class ThreadFlagsTwinsTest < ThreadFlagsCase
    def test_two_live_ledgers_with_the_same_title_at_one_place_are_duplicates
        twin(quote: "something else entirely")

        assert_equal [%w[duplicate-goal G1]], flagged
    end

    def test_the_same_quote_is_a_duplicate_whatever_the_case_and_marks
        twin(title: "Another title", quote: "BUILD the thing -- now!")

        assert_equal [%w[duplicate-goal G1]], flagged
    end

    def test_a_side_goal_is_not_the_ledgers_goal_for_a_duplicate
        goal_step
        side_goal("write the docs")
        twin(title: "Side write the docs", quote: "write all the documents")

        assert_empty refs("duplicate-goal")
    end

    def test_the_twins_side_goal_is_not_its_goal_either
        twin(title: "Another one", quote: "another quote entirely")
        ok("goal", GAMMA, "G1", "--next", "go")
        ok("goal", GAMMA, "--quote", "build the thing now", "--title",
           "Build the thing", "--short", "x", "--parent", "G1")

        assert_empty refs("duplicate-goal")
    end

    def test_a_different_goal_is_no_duplicate
        twin(title: "Write the docs", quote: "write all the documents")

        assert_empty flagged
    end

    def test_a_ledger_at_another_place_is_no_duplicate
        ok("new", "/work/gamma/LEDGER.md", "--goal", "build the thing now",
           "--title", "Build the thing", "--short", "x", "--date", "2026-11-21")

        assert_empty flagged
    end

    def test_a_closed_ledger_is_no_duplicate_and_has_no_flags
        twin
        db[:ledgers].where(place: "/work/beta", name: "two")
                    .update(closed_at: 1)

        assert_empty flagged
    end

    def test_the_other_ledger_is_flagged_on_its_own_goal
        twin
        gamma = db[:ledgers].where(name: "two").get(:id)
        snapshot = Ledger::Snapshot.read(db, gamma)
        flags = Ledger::Derive.read(db, snapshot, now: NOW).flags

        assert_equal ["duplicate-goal"], flags.map(&:rule)
        assert_includes flags.first.text, "L#{@beta}"
    end
end
