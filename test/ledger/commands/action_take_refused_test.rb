# frozen_string_literal: true

require_relative "action_case"

# `--take N<n>` refused, with nothing written or taken: an entry that
# asked for another action or another target, a note, a write that files no
# action, an entry taken before or unknown, a command that refuses.
class ActionTakeRefusedTest < ActionCase
    def test_an_entry_that_asked_for_another_action_is_not_taken
        id = send_action("merge", "P2", into: "P1")

        assert_refused("not-a-thread", BETA, "P3", "--take", id,
                       "#{id} is not a request to not-a-thread P3: it is " \
                       "merge P2 into P1")
    end

    def test_an_entry_that_asked_for_another_target_is_not_taken
        id = send_action("re-parent", "P3", parent: "P1")

        assert_refused("piece", BETA, "P3", "--parent", "G1", "--take", id,
                       "is not a request to re-parent P3 G1")
        assert_equal [nil], taken
    end

    def test_a_note_is_no_request
        Ledger::Inbox.append(@journal, BETA, [{ "text" => "hi" }], actor: "v")

        assert_refused("merge", BETA, "P2", "--into", "P1", "--take", "N1",
                       "N1 is not a request to merge P2 P1: it is no tree " \
                       "action")
    end

    def test_a_take_with_no_action_flag_is_refused
        id = send_action("re-parent", "P3", parent: "P1")

        assert_refused("piece", BETA, "P3", "--take", id,
                       "--take is for the entry of a tree action")
    end

    def test_an_entry_taken_before_or_unknown_is_refused
        id = send_action("merge", "P2", into: "P1")
        ok("take", BETA, id)

        assert_refused("merge", BETA, "P2", "--into", "P1", "--take", id,
                       "#{id} was already taken")
        assert_refused("merge", BETA, "P2", "--into", "P1", "--take", "N9",
                       "no inbox entry N9")
    end

    def test_the_command_that_refuses_takes_nothing
        id = send_action("merge", "P2", into: "P2")

        assert_refused("merge", BETA, "P2", "--into", "P2", "--take", id,
                       "cannot be merged into itself")
        assert_equal [nil], taken
    end

    def test_a_supersede_entry_is_taken_by_nothing_but_its_command
        ok("user-ask", BETA, "Fold again", "--quote", "fold them again",
           "--under", "P2")
        id = send_action("supersede", "U1", by: "U2")
        ok("user-ask", BETA, "U1", "--answer", "folded")

        assert_refused("user-ask", BETA, "U1", "--acted", "--take", id,
                       "is not a request to acted-on U1")
        assert_refused("user-ask", BETA, "U1", "--by", "U3", "--take", id,
                       "no ask of this ledger")
    end
end
