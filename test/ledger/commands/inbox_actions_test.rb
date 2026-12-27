# frozen_string_literal: true

require_relative "helper"

# `inbox`: the tree actions the viewer sent, each headed by what it asks
# and listed with the exact command a session files it with. An action
# entry that is not well formed is refused at the append
# (inbox_actions_refused_test.rb).
class InboxActionsTest < CommandCase
    AT = "2026-12-25 09:00:00"
    NOW = Time.new(2026, 12, 25, 9)

    def send_action(action, item, text = "", **fields)
        entry = { "action" => action, "item" => item, "text" => text,
                  **fields.transform_keys(&:to_s) }
        Ledger::Inbox.append(@journal, BETA, [entry], actor: "viewer:anna",
                                                      now: NOW)
    end

    # The lines `inbox` prints for the one entry sent.
    def listed = ok("inbox", BETA).lines.map(&:chomp)

    def assert_listed(head, *lines)
        assert_equal ["N1 (#{AT}, #{head}):", *lines.map { "    #{it}" }],
                     listed
    end

    def test_a_re_parent_is_listed_with_the_command_of_its_item
        send_action("re-parent", "P3", parent: "P1")
        assert_listed("re-parent P3 under P1",
                      "file it: ledger piece PATH P3 --parent P1 --take N1")
    end

    def test_a_re_parent_of_a_question_and_of_a_noticed_line
        send_action("re-parent", "O2", parent: "G1")
        send_action("re-parent", "Z4", parent: "O1")
        shown = ok("inbox", BETA)

        assert_includes shown, "ledger ask PATH O2 --parent G1 --take N1"
        assert_includes shown, "ledger edit PATH Z4 --parent O1 --take N2"
    end

    def test_a_park_is_listed_with_its_trigger_and_why
        send_action("park", "P3", "wait for the colours",
                    trigger: "state P4 verified")
        assert_listed("park P3 until state P4 verified",
                      "wait for the colours",
                      "file it: ledger piece PATH P3 --status deferred " \
                      "--until 'wait for the colours' --trigger " \
                      "'state P4 verified' --take N1")
    end

    def test_a_park_with_no_why_waits_on_its_trigger
        send_action("park", "P3", trigger: "date 2027-01-05")
        assert_includes listed.last,
                        "--until 'date 2027-01-05' --trigger 'date 2027-01-05'"
    end

    def test_a_merge_is_listed
        send_action("merge", "P2", into: "P1")
        assert_listed("merge P2 into P1",
                      "file it: ledger merge PATH P2 --into P1 --take N1")
    end

    def test_a_not_a_thread_is_listed_with_its_why
        send_action("not-a-thread", "Z2", "it's a passing remark")
        assert_listed("Z2 is not a thread", "it's a passing remark",
                      "file it: ledger not-a-thread PATH Z2 --why " \
                      "'it'\\''s a passing remark' --take N1")
    end

    def test_an_open_here_is_listed_as_a_piece_or_a_noticed_line
        send_action("open-here", "P1", "check the rules")
        assert_listed("open a thread under P1", "check the rules",
                      "file it: ledger piece PATH new --title 'check the " \
                      "rules' --parent P1 --route ROUTE --take N1",
                      "file it: ledger noticed PATH 'check the rules' " \
                      "--parent P1 --take N1")
    end

    def test_a_done_and_back_is_listed_with_the_parent_to_write
        send_action("done-and-back", "P3")
        assert_listed("P3 is done: back to its parent",
                      "file it: ledger piece PATH P3 --status verified " \
                      "--verified-by WHO --evidence WHAT --take N1",
                      "then write its parent: the return point is taken " \
                      "once the parent is written after it")
    end

    def test_a_supersede_is_listed
        send_action("supersede", "U1", by: "U3")
        assert_listed("U1 is superseded by U3",
                      "file it: ledger user-ask PATH U1 --by U3 --take N1")
    end

    def test_an_open_is_listed_as_a_thread_written_and_the_line_retired
        send_action("open", "Z4", "make it a piece")
        retire = "&& ledger retire PATH Z4 --why 'opened as CODE' --take N1"
        assert_listed("open Z4 as a piece or a question", "make it a piece",
                      "file it: ledger piece PATH new --title TITLE " \
                      "--route ROUTE #{retire}",
                      "file it: ledger ask PATH QUESTION --title TITLE " \
                      "#{retire}")
    end

    def test_a_keep_is_listed_with_the_reason_to_file
        send_action("keep", "Z4", "it's the next release's")
        assert_listed("keep Z4 noticed", "it's the next release's",
                      "file it: ledger edit PATH Z4 --keep " \
                      "'it'\\''s the next release'\\''s' --take N1")
    end

    def test_an_acted_on_is_listed
        send_action("acted-on", "U1")
        assert_listed("U1 was acted on",
                      "file it: ledger user-ask PATH U1 --acted --take N1")
    end
end
