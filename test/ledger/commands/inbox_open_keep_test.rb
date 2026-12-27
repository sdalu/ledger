# frozen_string_literal: true

require_relative "action_case"

# The entries of a noticed line the user opens or keeps, and of an ask the
# user says was acted on, filed by the commands that list them
# (`retire`, `edit --keep`, `user-ask --acted`), each taking its entry in
# its own write (ActionCase's ledger: the noticed line Z1 under P2, the ask
# U1 under P2).
class InboxOpenKeepTest < ActionCase
    def noticed_row = db[:noticed].where(ledger_id: @beta, id: 1).first

    def test_an_open_is_filed_by_writing_the_thread_then_retiring_the_line
        id = send_action("open", "Z1", "make it a piece")
        ok("piece", BETA, "new", "--title", "The remark", *ROUTE_ARGS)
        out = ok("retire", BETA, "Z1", "--why", "opened as P4", "--take", id)

        assert_filed(out)
        assert_equal "opened as P4", noticed_row[:retired_why]
        refute Ledger::Expiry.live?(noticed_row)
    end

    def test_a_retire_takes_only_the_open_of_its_own_line
        id = send_action("open", "Z2", "another")

        assert_refused("retire", BETA, "Z1", "--why", "x", "--take", id,
                       "is not a request to open Z1")
        assert_equal [nil], taken
        assert_nil noticed_row[:retired_event_id]
    end

    def test_a_retire_takes_no_entry_for_a_fact
        ok("fact", BETA, "port 80 is open — ss output")
        id = send_action("open", "Z1")

        assert_refused("retire", BETA, "F1", "--why", "x", "--take", id,
                       "--take is for the entry of a tree action")
    end

    def test_a_keep_is_filed_and_the_line_stays_live_marked_kept
        id = send_action("keep", "Z1", "the release needs it")
        out = ok("edit", BETA, "Z1", "--keep", "the release needs it",
                 "--take", id)

        assert_filed(out)
        assert_includes out, "a passing remark [kept: the release needs it]"
        assert Ledger::Expiry.live?(noticed_row)
        assert_equal "the release needs it", noticed_row[:kept_why]
        assert_includes markdown, "- a passing remark [kept: the release " \
                                  "needs it]"
    end

    def test_a_keep_takes_the_reason_the_user_gave_and_no_other
        id = send_action("keep", "Z1", "the release needs it")

        assert_refused("edit", BETA, "Z1", "--keep", "my own reason",
                       "--take", id, "is not a request to keep Z1")
        assert_nil noticed_row[:kept_why]
    end

    def test_a_line_is_kept_once_and_a_retired_one_not_at_all
        ok("edit", BETA, "Z1", "--keep", "later")

        assert_refused("edit", BETA, "Z1", "--keep", "again",
                       "Z1 is already kept: later")
        ok("retire", BETA, "Z1", "--why", "gone")
        assert_refused("edit", BETA, "Z1", "--keep", "again",
                       "Z1 is already out of the live list")
    end

    def test_keep_is_a_noticed_lines_alone
        assert_refused("edit", BETA, "F1", "--keep", "x",
                       "--keep is a noticed line's")
        assert_refused("edit", BETA, "Z1", "--keep", "", "--keep is empty")
    end

    def test_an_acted_on_is_filed_by_user_ask_acted
        ok("user-ask", BETA, "U1", "--answer", "folded")
        id = send_action("acted-on", "U1")
        out = ok("user-ask", BETA, "U1", "--acted", "--take", id)

        assert_filed(out)
        assert_equal "acted-on", db[:asks].where(ledger_id: @beta, n: 1)
                                          .get(:state)
    end

    def test_an_acted_on_takes_no_other_entry_and_only_an_answered_ask
        id = send_action("supersede", "U1", by: "U2")
        done = send_action("acted-on", "U1")

        assert_refused("user-ask", BETA, "U1", "--acted", "--take", done,
                       "U1 is asked, so it cannot be acted on")
        ok("user-ask", BETA, "U1", "--answer", "folded")
        assert_refused("user-ask", BETA, "U1", "--acted", "--take", id,
                       "is not a request to acted-on U1")
        ok("user-ask", BETA, "U1", "--acted", "--take", done)
        assert_refused("user-ask", BETA, "U1", "--acted",
                       "U1 is acted-on, so it cannot be acted on")
    end
end
