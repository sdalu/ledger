# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_commands"
require_relative "support/pane_page"

# The pane's open and keep on a noticed line and acted on on an ask: each
# form files its entry with the fields the tool takes
# (Ledger::InboxAction), a refusal says why and files nothing, and the
# pane shows a kept line as kept.
class ThreadsPaneKindsTest < ViewerTest
    include PanePage

    def tree_form(id, action) = form_of(pane(id), %(data-action="#{action}"))

    def file(markup, fields = [])
        before = sent.length
        post_form(markup, fields)

        assert_equal 303, last_response.status
        assert_equal before + 1, sent.length, "one entry per form"
        sent.last
    end

    def test_an_open_form_files_the_note
        entry = file(tree_form("Z3", "open"), [["text", "a piece, please"]])

        assert_equal({ "ref" => nil, "action" => "open", "item" => "Z3",
                       "text" => "a piece, please" },
                     entry.except("id", "at"))
    end

    def test_an_open_needs_no_note
        entry = file(tree_form("Z3", "open"))

        assert_equal ["open", "Z3", ""], entry.values_at("action", "item",
                                                         "text")
    end

    def test_a_keep_form_needs_and_files_its_reason
        html = tree_form("Z3", "keep")

        assert_includes html, 'data-required="text"'
        entry = file(html, [["text", "the release needs it"]])

        assert_equal ["keep", "Z3", "the release needs it"],
                     entry.values_at("action", "item", "text")
    end

    def test_a_keep_without_a_reason_is_refused_and_files_nothing
        before = sent.length
        post_form(tree_form("Z3", "keep"))

        assert_equal 409, last_response.status
        assert_includes last_response.body, "needs why it is kept"
        assert_equal before, sent.length
    end

    def test_the_noticed_line_leads_with_its_four_actions_as_buttons
        html = pane("Z3")[%r{<section[^>]*data-section="noticed".*?</section>}m]

        %w[open keep not-a-thread re-parent].each do |action|
            assert_includes html, %(data-tree="#{action}")
        end
        refute_includes html, "aria-disabled"
    end

    def test_a_kept_line_is_shown_kept_and_takes_no_second_keep
        LedgerCommands.run(@journal, "edit", @ledger, "Z3", "--keep", "later")
        html = pane("Z3")

        assert_includes html, "kept by you: later"
        assert_includes html, "Keep: Z3 is already kept: later"
        act("keep", "Z3", text: "again")

        assert_equal 409, last_response.status
        assert_includes last_response.body, "Z3 is already kept: later"
    end

    def test_a_kept_line_stays_in_the_tree_with_its_reason
        LedgerCommands.run(@journal, "edit", @ledger, "Z3", "--keep", "later")
        https "/l/#{@lid}"

        assert_includes last_response.body, "kept by you: later"
    end

    def test_an_acted_on_form_files_the_ask
        entry = file(tree_form("U1", "acted-on"))

        assert_equal %w[acted-on U1], entry.values_at("action", "item")
        assert_includes pane("U1"), "Acted on sent, not filed"
    end

    def test_an_ask_not_yet_answered_is_not_acted_on
        html = pane("U4")

        assert_includes html, "Acted on: U4 is asked: only an answered or " \
                              "read ask is acted on."
        assert_empty forms(html, 'data-action="acted-on"')
    end
end
