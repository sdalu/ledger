# frozen_string_literal: true

require "test_helper"
require_relative "support/tree_actions"

# The tree actions the page will send to /say (re-parent, park, merge,
# not-a-thread, open-here, done-and-back, supersede): each is filed as an
# inbox entry of the viewer with no `ref`, never as a change to an item.
# What is refused is test/tree_actions_refused_test.rb's.
class TreeActionsTest < ViewerTest
    include TreeActions

    # The send answered by the page's inbox, filed as ENTRY.
    def assert_filed(entry)
        assert_equal 303, last_response.status
        assert_equal "/l/#{@lid}#inbox", last_response.headers["Location"]
        assert_equal entry, sent.last.except("id", "at")
        assert_filed_by_viewer
    end

    def assert_filed_by_viewer
        assert_match(/\Aviewer:/, actors.last)
        assert_nil inbox_rows.last[:ref]
    end

    def test_a_re_parent_is_filed_and_changes_no_item
        before = items
        act("re-parent", "P1", parent: "P13")

        assert_filed("ref" => nil, "action" => "re-parent", "item" => "P1",
                     "parent" => "P13", "text" => "")
        assert_equal before, items
    end

    def test_a_re_parent_of_a_question_and_of_a_noticed_line
        act("re-parent", "O1", parent: "G2")
        act("re-parent", "Z3", parent: "P14")

        assert_equal(%w[O1 Z3], sent.map { it["item"] })
    end

    def test_a_park_is_filed_with_its_trigger_and_why
        act("park", "P1", trigger: "state P4 verified", text: "wait for P4")

        assert_filed("ref" => nil, "action" => "park", "item" => "P1",
                     "trigger" => "state P4 verified", "text" => "wait for P4")
    end

    def test_a_merge_is_filed
        act("merge", "P1", into: "P9")

        assert_filed("ref" => nil, "action" => "merge", "item" => "P1",
                     "into" => "P9", "text" => "")
    end

    def test_a_not_a_thread_is_filed_with_its_why
        act("not-a-thread", "P9", text: "a passing remark")

        assert_filed("ref" => nil, "action" => "not-a-thread", "item" => "P9",
                     "text" => "a passing remark")
    end

    def test_a_noticed_line_is_not_a_thread
        act("not-a-thread", "Z3", text: "no thread")

        assert_equal "Z3", sent.last["item"]
    end

    def test_an_open_here_is_filed_with_the_title
        act("open-here", "P13", text: "check the rules")

        assert_filed("ref" => nil, "action" => "open-here", "item" => "P13",
                     "text" => "check the rules")
    end

    def test_a_done_and_back_is_filed
        act("done-and-back", "P14")

        assert_filed("ref" => nil, "action" => "done-and-back",
                     "item" => "P14", "text" => "")
    end

    def test_a_supersede_is_filed
        act("supersede", "U4", by: "U6")

        assert_filed("ref" => nil, "action" => "supersede", "item" => "U4",
                     "by" => "U6", "text" => "")
    end

    def test_an_action_is_no_answer_to_a_card
        act("merge", "P1", into: "P9")
        say([%w[ref O1], ["choice", "A = outline; none"]])

        assert_equal 303, last_response.status
    end

    def test_the_session_lists_the_action_it_files
        act("merge", "P1", into: "P9")
        shown = Ledger::Hooks::Entry.show(inbox_rows.last)

        assert_includes shown, "merge P1 into P9"
        assert_includes shown, "ledger merge PATH P1 --into P9 --take N"
    end

    def test_an_action_needs_the_token_and_a_session
        clear_cookies
        before = counts
        https "/l/#{@lid}/say", :post, "token=x&action=merge&item=P1&into=P9"

        assert_equal before, counts
        refute_equal 303, last_response.status
    end
end
