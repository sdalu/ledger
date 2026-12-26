# frozen_string_literal: true

require_relative "action_case"

# `--take N<n>` on the commands that file a tree action the viewer sent:
# the entry is taken in the command's own write, when it asked for what
# the command does (ActionCase's ledger). What is refused is
# action_take_refused_test.rb's.
class ActionTakeTest < ActionCase
    def test_a_piece_is_re_parented_on_its_entry
        id = send_action("re-parent", "P3", parent: "P1")
        out = ok("piece", BETA, "P3", "--parent", "P1", "--take", id)

        assert_filed(out)
        assert_equal "P1", under("P3")
    end

    def test_a_piece_takes_its_parent_off_on_its_entry
        id = send_action("re-parent", "P3", parent: "none")
        out = ok("piece", BETA, "P3", "--parent", "none", "--take", id)

        assert_filed(out)
        assert_nil under("P3")
    end

    def test_an_action_may_name_a_goal_and_an_open_here_its_place
        Ledger::InboxAction.check!("action" => "re-parent", "item" => "G1",
                                   "parent" => "P1", "text" => "")
        Ledger::InboxAction.check!("action" => "open-here", "item" => "P1",
                                   "text" => "look", "next" => "read it",
                                   "return" => "P1")
        assert_raises(Ledger::Refused) do
            Ledger::InboxAction.check!("action" => "open-here", "item" => "P1",
                                       "text" => "look", "next" => "a\nb")
        end
    end

    def test_a_question_is_re_parented_on_its_entry
        id = send_action("re-parent", "O1", parent: "P1")
        out = ok("ask", BETA, "O1", "--parent", "P1", "--take", id)

        assert_filed(out)
        assert_equal "P1", under("O1")
    end

    def test_a_noticed_line_is_re_parented_on_its_entry
        id = send_action("re-parent", "Z1", parent: "P1")
        out = ok("edit", BETA, "Z1", "--parent", "P1", "--take", id)

        assert_filed(out)
        assert_equal "P1", under("Z1")
    end

    def test_a_piece_is_parked_on_its_entry
        id = send_action("park", "P3", "wait for P1", trigger: "state P1 kept")
        out = ok("piece", BETA, "P3", "--status", "deferred", "--until",
                 "wait for P1", "--trigger", "state P1 kept", "--take", id)

        assert_filed(out)
        assert_equal "deferred", piece_row(3)[:status]
        assert_equal "state P1 kept", tree_row("P", piece_row(3)[:id])[:trigger]
    end

    def test_a_thread_is_merged_on_its_entry
        id = send_action("merge", "P2", into: "P1")
        out = ok("merge", BETA, "P2", "--into", "P1", "--take", id)

        assert_includes out, "merged: P2 into P1"
        assert_filed(out)
        assert_equal "obsolete", piece_row(2)[:status]
    end

    def test_an_item_that_is_no_thread_is_dropped_on_its_entry
        id = send_action("not-a-thread", "P3", "a side remark")
        out = ok("not-a-thread", BETA, "P3", "--why", "a side remark",
                 "--take", id)

        assert_filed(out)
        assert_equal "dropped", piece_row(3)[:status]
    end

    def test_a_thread_is_opened_here_as_a_piece_on_its_entry
        id = send_action("open-here", "P1", "check the rules")
        out = ok("piece", BETA, "new", "--title", "check the rules",
                 *ROUTE_ARGS, "--parent", "P1", "--take", id)

        assert_filed(out)
        assert_equal "P1", under("P4")
    end

    def test_a_thread_is_opened_here_as_a_noticed_line_on_its_entry
        id = send_action("open-here", "P1", "an old rule")
        out = ok("noticed", BETA, "an old rule", "--parent", "P1", "--take", id)

        assert_filed(out)
        assert_equal "P1", under("Z2")
    end

    def test_a_piece_is_done_and_back_on_its_entry
        id = send_action("done-and-back", "P3")
        out = ok("piece", BETA, "P3", "--status", "verified", "--verified-by",
                 "me", "--evidence", "seen", "--take", id)

        assert_filed(out)
        assert_equal "verified", piece_row(3)[:status]
    end

    def test_an_ask_is_superseded_on_its_entry
        ok("user-ask", BETA, "Fold again", "--quote", "fold them again",
           "--under", "P2")
        id = send_action("supersede", "U1", by: "U2")
        out = ok("user-ask", BETA, "U1", "--by", "U2", "--take", id)

        assert_filed(out)
        assert_equal "superseded", db[:asks].where(n: 1).get(:state)
    end

    def test_a_dry_run_takes_nothing
        id = send_action("merge", "P2", into: "P1")
        ok("merge", BETA, "P2", "--into", "P1", "--take", id, "--dry-run")

        assert_equal [nil], taken
    end
end
