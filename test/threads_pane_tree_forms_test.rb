# frozen_string_literal: true

require "test_helper"
require_relative "support/pane_page"

# The tree actions of the pane, as the page's script posts them: each form,
# filled as a user would, files one entry in the ledger's inbox with the
# fields the tool takes (Ledger::InboxAction), and the pane then shows it as
# sent and not filed, without its form.
class ThreadsPaneTreeFormsTest < ViewerTest
    include PanePage

    def tree_form(id, action) = form_of(pane(id), %(data-action="#{action}"))

    # Posts `markup` filled with `fields`; the one entry it filed.
    def file(markup, fields = [])
        before = sent.length
        post_form(markup, fields)

        assert_equal 303, last_response.status
        assert_equal before + 1, sent.length, "one entry per form"
        sent.last
    end

    def test_a_re_parent_form_files_the_item_and_the_new_parent
        entry = file(tree_form("P14", "re-parent"), [%w[parent G2]])

        assert_equal({ "ref" => nil, "action" => "re-parent", "item" => "P14",
                       "parent" => "G2", "text" => "" },
                     entry.except("id", "at"))
    end

    def test_a_park_form_files_the_trigger_the_script_composes
        entry = file(tree_form("P1", "park"),
                     [["trigger", "state P4 verified"], %w[text wait]])

        assert_equal ["park", "P1", "state P4 verified", "wait"],
                     entry.values_at("action", "item", "trigger", "text")
    end

    def test_a_park_form_offers_each_trigger_kind_its_own_field_id
        html = tree_form("P1", "park")
        ids = html.scan(/<(?:input|select)[^>]*id="([^"]+)"/).flatten

        assert_equal ids.uniq, ids
        %w[state peer session date].each do |kind|
            assert(ids.any? { it.start_with?("f-P1-park-#{kind}-") }, kind)
        end
    end

    def test_a_merge_form_files_the_target_and_asks_to_confirm
        html = tree_form("P1", "merge")

        assert_match(/data-confirm="Merge joins/, html)
        entry = file(html, [%w[into P9]])

        assert_equal %w[merge P1 P9], entry.values_at("action", "item", "into")
    end

    def test_a_not_a_thread_form_files_its_why
        entry = file(tree_form("P1", "not-a-thread"), [["text", "a remark"]])

        assert_equal ["not-a-thread", "P1", "a remark"],
                     entry.values_at("action", "item", "text")
    end

    def test_a_noticed_line_takes_not_a_thread_and_re_parent_only
        html = pane("Z3")

        assert_includes html, "Merge: takes piece, question, not noticed lines"
        assert_includes html, 'data-action="not-a-thread"'
        assert_includes html, 'data-action="re-parent"'
        refute_includes html, 'data-action="merge"'
    end

    def test_a_re_parent_may_take_the_parent_off_and_move_a_goal
        entry = file(tree_form("P14", "re-parent"), [%w[parent none]])

        assert_equal %w[re-parent P14 none],
                     entry.values_at("action", "item", "parent")
        entry = file(tree_form("G2", "re-parent"), [%w[parent P3]])

        assert_equal %w[G2 P3], entry.values_at("item", "parent")
    end

    def test_an_open_here_form_files_its_next_step_and_return_point
        entry = file(tree_form("P13", "open-here"),
                     [["text", "check it"], ["next", "read the sheet"],
                      %w[return P13]])

        assert_equal ["check it", "read the sheet", "P13"],
                     entry.values_at("text", "next", "return")
        assert_includes pane("P13"), "Open a thread here sent, not filed"
    end

    def test_an_open_here_form_files_the_title_on_a_goal_a_piece_a_question
        %w[G2 P13 O1].each do |id|
            entry = file(tree_form(id, "open-here"), [["text", "check #{id}"]])

            assert_equal ["open-here", id, "check #{id}"],
                         entry.values_at("action", "item", "text")
        end
    end

    def test_a_done_and_back_form_files_the_item_alone
        entry = file(tree_form("P14", "done-and-back"))

        assert_equal %w[done-and-back P14], entry.values_at("action", "item")
    end

    def test_a_supersede_form_files_the_ask_replacing_it
        entry = file(tree_form("U1", "supersede"), [%w[by U6]])

        assert_equal %w[supersede U1 U6],
                     entry.values_at("action", "item", "by")
    end

    def test_the_form_of_a_sent_action_is_gone_and_a_line_names_it
        file(tree_form("P14", "re-parent"), [%w[parent G2]])
        html = pane("P14")

        assert_empty forms(html, 'data-action="re-parent"')
        assert_includes html, "Re-parent sent, not filed"
    end

    def test_a_refused_form_files_nothing_and_says_why
        before = entries.length
        post_form(tree_form("P14", "re-parent"), [%w[parent P15]])

        assert_equal 409, last_response.status
        assert_includes last_response.body, "cannot sit under itself"
        assert_equal before, entries.length
    end
end
