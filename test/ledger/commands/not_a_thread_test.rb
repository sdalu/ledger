# frozen_string_literal: true

require_relative "merge_case"

# `not-a-thread`: a planned piece dropped, a noticed line retired, each a
# correction by me, in one write; an ask is refused, it stays.
class NotAThreadTest < MergeCase
    def setup
        super
        ok("noticed", BETA, "a passing remark", "--parent", "P2")
    end

    def decisions = db[:decisions].select_map(%i[body by])

    def not_thread_rows
        db[:outcomes].where(rule: "threads.not-a-thread")
                     .select_map(%i[ref detail])
    end

    def test_a_planned_piece_is_dropped
        out = ok("not-a-thread", BETA, "P3", "--why", "a side remark")

        assert_equal "not a thread: P3 (dropped)", out.lines.first.chomp
        assert_equal "dropped", piece_row(3)[:status]
        assert_equal [["P3 is not a thread: a side remark", "me"]], decisions
    end

    def test_a_noticed_line_is_retired
        out = ok("not-a-thread", BETA, "Z1", "--why", "no thread")

        assert_equal "not a thread: Z1 (retired)", out.lines.first.chomp
        row = db[:noticed].first
        assert_equal "no thread", row[:retired_why]
        refute_nil row[:retired_event_id]
    end

    def test_a_noticed_line_with_no_reason_says_so
        ok("not-a-thread", BETA, "Z1")

        assert_equal "not a thread", db[:noticed].get(:retired_why)
        assert_equal [["Z1 is not a thread", "me"]], decisions
    end

    def test_the_users_word_goes_in_the_decision
        ok("not-a-thread", BETA, "P3", "--quote", "that is not a thread",
           "--said-in", "the chat")

        assert_equal [["P3 is not a thread. The user said: " \
                       "\"that is not a thread\"", "me"]], decisions
    end

    def test_each_is_one_write_and_undo_restores_it
        %w[P3 Z1].each do |code|
            before = snapshot
            count = events
            ok("not-a-thread", BETA, code)

            assert_equal count + 1, events, code
            assert_equal "not-a-thread", last_event[:command]
            ok("undo", BETA)

            assert_equal before, snapshot, code
        end
    end

    def test_the_event_is_recorded_after_the_write
        ok("not-a-thread", BETA, "P3", "--why", "a side remark")
        ok("not-a-thread", BETA, "Z1")

        assert_equal [["P3", "a side remark"], [nil, "ref Z1"]],
                     not_thread_rows
    end

    def test_a_dry_run_writes_and_records_nothing
        count = events
        ok("not-a-thread", BETA, "P3", "--dry-run")

        assert_equal count, events
        assert_empty not_thread_rows
        assert_equal "planned", piece_row(3)[:status]
    end

    def test_a_piece_out_or_done_is_refused
        ok("piece", BETA, "P3", "--status", "out", "--session", "s1")
        assert_refused("not-a-thread", BETA, "P3", "is out")
        ok("piece", BETA, "P3", "--status", "verified", "--evidence", "ran",
           "--verified-by", "me")

        assert_refused("not-a-thread", BETA, "P3", "is verified")
    end

    def test_a_noticed_line_already_retired_is_refused
        ok("not-a-thread", BETA, "Z1")

        assert_refused("not-a-thread", BETA, "Z1", "already out of the live")
    end

    def test_an_ask_stays_and_the_refusal_points_to_the_moves
        asks = db[:asks].all

        assert_refused("not-a-thread", BETA, "U1",
                       "an ask stays: supersede it (user-ask PATH U<n> --by")
        assert_refused("not-a-thread", BETA, "U1",
                       "user-ask PATH --not-an-ask QUOTE")
        assert_equal asks, db[:asks].all
        assert_equal 0, db[:decisions].count
    end

    def test_other_items_are_refused
        assert_refused("not-a-thread", BETA, "O1", "takes P<n> or Z<n>")
        assert_refused("not-a-thread", BETA, "G1", "takes P<n> or Z<n>")
        assert_refused("not-a-thread", BETA, "P9", "is not this ledger's")
    end

    def test_a_line_break_in_the_reason_is_refused
        assert_refused("not-a-thread", BETA, "P3", "--why", "a\nb",
                       "--why holds a line break")
    end
end
