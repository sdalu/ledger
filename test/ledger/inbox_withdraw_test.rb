# frozen_string_literal: true

require_relative "commands/helper"

# `Ledger::InboxWithdraw`: the user takes back an entry the viewer sent,
# only while no session has taken it and only the sender, in one write; a
# take and a withdraw of one entry come one after the other and the second
# is refused with its reason.
class InboxWithdrawTest < CommandCase
    def setup
        super
        @id = send_note("warm").first
    end

    def send_note(text, actor: "viewer:anna")
        Ledger::Inbox.append(@journal, BETA, [{ "text" => text }], actor:)
    end

    def withdraw(id = @id, actor: "viewer:anna")
        Ledger::InboxWithdraw.call(@journal, BETA, id, actor:)
    end

    def refused(id = @id, actor: "viewer:anna")
        error = assert_raises(Ledger::Refused) { withdraw(id, actor:) }
        error.message
    end

    def test_an_entry_no_session_took_is_removed_in_one_event
        assert_equal @id, withdraw

        assert_empty db[:inbox_entries].all
        assert_equal ["withdraw", "viewer:anna", "withdrew N1"],
                     last_event.values_at(:command, :actor, :summary)
    end

    def test_the_row_is_recorded_deleted_with_its_before
        withdraw
        row = db[:event_rows].where(event_id: last_event[:id]).first

        assert_equal ["inbox_entries", nil], row.values_at(:tbl, :after)
        refute_nil row[:before]
    end

    def test_a_number_is_never_given_again
        withdraw

        assert_equal ["N2"], send_note("again")
    end

    def test_an_entry_a_session_took_is_refused_naming_it
        ok("take", BETA, @id)
        before = state

        assert_match(/\AN1 is already taken by \S+ at \d{4}-/, refused)
        assert_equal before, state
        assert_equal 1, db[:inbox_entries].count
    end

    def test_another_sender_cannot_withdraw_it
        before = state

        assert_includes refused(actor: "viewer:bob"),
                        "N1 was sent by viewer:anna"
        assert_equal before, state
    end

    def test_an_unknown_and_an_ill_formed_entry_are_refused
        assert_equal "no inbox entry N9", refused("N9")
        assert_includes refused("O1"), "an entry is N<n>"
    end

    def test_an_entry_withdrawn_before_says_so
        withdraw

        assert_equal "N1 was withdrawn already", refused
    end

    def test_a_take_after_a_withdraw_is_refused_with_its_reason
        withdraw

        assert_refused("take", BETA, "N1",
                       "N1 was withdrawn by the user: there is nothing to file")
    end

    def test_a_withdraw_after_a_take_is_refused_and_the_take_stands
        ok("take", BETA, @id)
        refused

        refute_nil db[:inbox_entries].get(:taken_id)
    end

    def test_undo_passes_over_a_withdraw_as_over_an_inbox_event
        ok("noticed", BETA, "a remark")
        withdraw
        ok("undo", BETA)

        assert_empty db[:noticed].all
        assert_empty db[:inbox_entries].all
    end
end
