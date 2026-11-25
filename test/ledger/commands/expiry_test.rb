# frozen_string_literal: true

require_relative "expiry_case"

# `fact` and `noticed` with --until, and `edit --until`: the line is done
# in the write that records the event.
class ExpiryTest < ExpiryCase
    def test_a_fact_expires_when_its_piece_commit_is_recorded
        ok("fact", BETA, "port 80 — ss output", "--until", "P1:commit")
        ok("fact", BETA, "port 81 — ss output")
        assert_equal %w[F1 F2], facts
        assert_equal "P1:commit", doc["facts"].first["until"]
        commit

        assert_equal %w[F2], facts
    end

    def test_the_line_is_done_with_the_id_of_the_event_that_ended_it
        ok("fact", BETA, "port 80 — ss output", "--until", "P1:commit")
        commit

        assert_equal db[:events].max(:id), db[:facts].get(:done_event_id)
    end

    def test_a_noticed_line_expires_when_its_piece_is_verified
        ok("noticed", BETA, "stale after the sort", "--until", "P1:verified")
        commit
        assert_equal ["- stale after the sort"], doc["noticed"]
        verify

        assert_empty doc["noticed"]
        refute_nil db[:noticed].get(:done_event_id)
    end

    def test_the_other_event_does_not_end_it
        ok("fact", BETA, "a — b", "--until", "P1:verified")
        commit

        assert_equal %w[F1], facts
    end

    def test_done_lines_leave_show_and_stay_in_show_all
        ok("fact", BETA, "port 80 — ss output", "--until", "P1:commit")
        ok("noticed", BETA, "a side thing", "--until", "P1:commit")
        commit
        event = db[:facts].get(:done_event_id)

        refute_includes ok("show", BETA), "port 80"
        all = ok("show", BETA, "--all")
        assert_includes all, "- F1: port 80 — ss output [done E#{event}]"
        assert_includes all, "- a side thing (Z#{noticed_id}) [done E#{event}]"
    end

    def test_a_done_fact_is_still_shown_by_its_id
        ok("fact", BETA, "port 80 — ss output", "--until", "P1:commit")
        commit
        out = ok("show", BETA, "F1")

        assert_includes out, "until: P1:commit"
        assert_match(/^done: E\d+$/, out)
    end

    def test_the_undo_of_the_event_makes_the_line_live_again
        ok("fact", BETA, "port 80 — ss output", "--until", "P1:commit")
        commit
        ok("undo", BETA)

        assert_equal %w[F1], facts
        assert_nil db[:facts].get(:done_event_id)
    end

    def test_renumber_follows_the_piece
        ok("fact", BETA, "a — b", "--until", "P1:commit")
        ok("renumber", BETA, "P1", "P5")

        assert_equal "P5:commit", doc["facts"].first["until"]
    end

    def test_a_dry_run_writes_nothing
        before = state
        ok("fact", BETA, "a — b", "--until", "P1:commit", "--dry-run")
        ok("noticed", BETA, "a", "--until", "P1:commit", "--dry-run")

        assert_equal before, state
    end
end

# What --until refuses, and what `edit` does with it.
class ExpiryRefusalTest < ExpiryCase
    def test_a_form_other_than_the_two_events_is_refused
        ["P1:dropped", "P1", "F1:commit", "p1:commit", "P0:commit",
         "commit"].each do |bad|
            assert_refused("fact", BETA, "a — b", "--until", bad, FORM)
            assert_refused("noticed", BETA, "a", "--until", bad, FORM)
        end
    end

    def test_an_unknown_piece_is_refused
        assert_refused("fact", BETA, "a — b", "--until", "P9:commit",
                       "no P9 in this ledger")
    end

    def test_a_line_already_past_its_event_is_refused
        commit
        verify

        assert_refused("fact", BETA, "a — b", "--until", "P1:commit",
                       "P1 is already past it")
        assert_refused("noticed", BETA, "a", "--until", "P1:verified",
                       "P1 is already past it")
    end

    def test_edit_sets_and_clears_the_expiry
        ok("fact", BETA, "a — b")
        assert_includes ok("edit", BETA, "F1", "--until", "P1:commit"),
                        "until: P1:commit"
        ok("edit", BETA, "F1", "--until", "", "--text", "c")

        assert_nil db[:facts].get(:until_piece_id)
        assert_equal "c", db[:facts].get(:text)
    end

    def test_edit_until_on_a_noticed_line
        ok("noticed", BETA, "a")
        ok("edit", BETA, "Z#{noticed_id}", "--until", "P1:verified")
        verify

        assert_empty doc["noticed"]
    end

    def test_edit_until_is_refused_elsewhere_and_on_a_dead_line
        ok("constraint", BETA, "no legacy", "--where", "turn 3")
        assert_refused("edit", BETA, "C1", "--until", "P1:commit",
                       "--until is a fact's or a noticed line's")
        ok("fact", BETA, "a — b")
        ok("retire", BETA, "F1", "--why", "wrong")

        assert_refused("edit", BETA, "F1", "--until", "P1:commit",
                       "F1 is out of the live list")
    end
end
