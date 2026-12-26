# frozen_string_literal: true

require_relative "tree_case"

# `--trigger SPEC` on a piece: each kind of the closed list is kept and
# shown, the user's word and anything else is refused with the list, and
# arming is an outcome row.
class TriggerTest < TreeCase
    PARKED = ["--status", "deferred", "--until", "a trigger"].freeze
    LIST = "one of: state [LEDGER:]P<n>|O<n> STATE, ledger LEDGER closed, " \
           "peer SESSION, session PLACE, commit, date YYYY-MM-DD"

    def setup
        super
        piece_new("first")
        piece_new("second")
    end

    def arm(spec, ref = "P1") = ok("piece", BETA, ref, "--trigger", spec)

    def trigger_of(ref = "P1") = document["tree"].find { it["id"] == ref }

    def test_each_kind_is_kept_as_its_text
        ["state P2 dropped", "peer 4f2a", "session /work/other", "commit",
         "date 2999-01-02"].each do |spec|
            arm(spec)

            assert_equal spec, tree_row("P", row_id(:pieces, 1))[:trigger]
        end
    end

    def test_a_question_is_a_thing_to_wait_for
        ok("ask", BETA, "Which palette?", "--title", "Palette", "--problem",
           "colours clash", "--risk", "2/10 — a redraw", "--no-picture", "x")
        arm("state O1 answered")

        assert_equal "state O1 answered", trigger_of["trigger"]["spec"]
    end

    def test_spaces_are_squeezed_and_a_trailing_slash_dropped
        arm("session   /work/other/")

        assert_equal "session /work/other", trigger_of["trigger"]["spec"]
    end

    def test_it_comes_with_the_parking_in_one_write
        ok("piece", BETA, "P1", *PARKED, "--trigger", "commit")

        assert_equal "deferred", db[:pieces].where(n: 1).get(:status)
        assert_equal "armed", trigger_of["trigger"]["state"]
    end

    def test_show_and_json_carry_it_armed
        arm("commit")

        assert_match(/^trigger: commit \(armed \d{4}-/, ok("show", BETA, "P1"))
        assert_equal %w[commit armed],
                     trigger_of["trigger"].values_at("spec", "state")
        assert_nil trigger_of["trigger"]["fired_at"]
        assert_nil trigger_of("P2")["trigger"]
    end

    def test_an_empty_value_takes_it_off
        arm("commit")
        ok("piece", BETA, "P1", "--trigger", "")

        assert_nil tree_row("P", row_id(:pieces, 1))[:trigger]
        refute_includes ok("show", BETA, "P1"), "trigger"
    end

    def test_anything_else_is_refused_with_the_list
        ["when it rains", "state", "state P2", "state P2 nonsense",
         "state O1 verified", "peer", "session work/other", "commit now",
         "date 2999-13-01", "date tomorrow"].each do |bad|
            assert_refused("piece", BETA, "P1", "--trigger", bad, LIST)
        end
    end

    def test_the_users_word_is_no_trigger_the_thread_waits_on_you
        ["when you say push", "when I say go", "after my okay",
         "once you approve", "your word"].each do |bad|
            assert_refused("piece", BETA, "P1", "--trigger", bad,
                           "is your word, not a trigger: the thread waits " \
                           "on you, which `piece --awaits WORD` says")
        end
    end

    def test_a_watched_item_must_exist_and_not_be_there_already
        assert_refused("piece", BETA, "P1", "--trigger", "state P9 verified",
                       "no such item")
        ok("piece", BETA, "P2", "--status", "dropped")

        assert_refused("piece", BETA, "P1", "--trigger", "state P2 dropped",
                       "already there")
    end

    def test_a_date_is_a_day_to_come
        assert_refused("piece", BETA, "P1", "--trigger", "date 2020-01-01",
                       "has begun")
        assert_refused("piece", BETA, "P1", "--trigger",
                       "date #{Time.now.strftime("%F")}", "has begun")
    end

    def test_only_a_piece_parks
        goal_step

        assert_refused("goal", BETA, "G1", "--trigger", "commit",
                       "--trigger is for pieces")
        assert_refused("noticed", BETA, "a line", "--trigger", "commit",
                       "--trigger is for pieces")
    end
end
