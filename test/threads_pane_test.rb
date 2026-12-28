# frozen_string_literal: true

require "test_helper"
require_relative "support/pane_page"

# The pane of an item (GET /l/ID/pane/ITEM) for each kind of item: the
# case, the answer or the choices first, then where it stands, the folds,
# the comment and the tree actions. The forms in it are the next file's.
class ThreadsPaneTest < ViewerTest
    include PanePage

    def kind_of(html) = html[/data-kind="(\w+)"/, 1]

    def test_a_program_without_a_session_is_refused
        https "/l/#{@lid}/pane/P1"
        # signed in by setup; a second client has none
        header "Cookie", ""
        https "/l/#{@lid}/pane/P1"

        assert_includes [401, 302], last_response.status
    end

    def test_an_item_the_ledger_lacks_has_no_pane
        https "/l/#{@lid}/pane/P999"

        assert_equal 404, last_response.status
    end

    def test_a_goal_leads_with_its_quote_and_folds_its_criteria
        html = pane("G1")

        assert_equal "goal", kind_of(html)
        assert_includes html, "a page for the threads"
        assert_includes html, "Criteria"
        assert_includes html, "Where it stands"
        assert_includes html, "none: a goal"
    end

    def test_a_piece_awaiting_a_word_leads_with_its_approval
        html = pane("P4")

        assert_equal "piece", kind_of(html)
        assert_operator html.index("Your approval"), :<, html.index("Plan")
        assert_includes html, "waits for your word: your go"
        assert_match(/name="word" value="other"/, html)
        assert_includes html, "risk"
    end

    def test_a_piece_says_where_it_stands
        html = pane("P14")

        assert_includes html, "Parent"
        assert_includes html, "P13"
        assert_includes html, "run the browsers"
        assert_includes html, "Return point"
    end

    def test_a_question_leads_with_its_choices_and_the_recommendation
        html = pane("O1")

        assert_equal "question", kind_of(html)
        assert_operator html.index("Your answer"), :<,
                        html.index("Where it stands")
        assert_equal 2, html.scan('name="choice"').length
        assert_includes html, "recommended"
        assert_includes html, "The case"
    end

    def test_an_answered_ask_shows_its_answer_and_a_mark_read
        html = pane("U1")

        assert_equal "ask", kind_of(html)
        assert_includes html, "Tabs switch views."
        assert_includes html, "Your words"
        assert_includes html, 'data-form="read"'
        assert_includes html, "You also asked"
    end

    def test_an_ask_not_answered_yet_says_whose_turn_it_is
        html = pane("U4")

        assert_includes html, "The session has not answered yet."
        refute_includes html, 'data-form="read"'
    end

    def test_a_read_ask_offers_no_mark
        html = pane("U2")

        refute_includes html, 'name="ref" value="U2"'
        assert_includes html, "Nothing to mark"
    end

    def test_a_noticed_line_shows_its_words
        html = pane("Z3")

        assert_equal "noticed", kind_of(html)
        assert_includes html, "an old rule may be unused"
        assert_includes html, "search the sheets for it"
    end

    def test_a_reference_in_the_words_is_a_link_that_selects_it
        html = pane("P14")

        link = %r{<a class="code[^"]*" href="#outline/P13" data-code="P13"}
        assert_match(link, html)
    end

    def test_an_item_a_tree_action_refuses_says_why
        html = pane("U1")

        assert_match(/aria-disabled="true"[^>]*>Park/, html)
        assert_includes html, "takes piece, not asks"
    end

    def test_the_commands_a_session_files_with_name_the_path
        html = pane("P14")

        assert_includes html, "ledger merge PATH P14 --into TARGET"
        assert_includes html, "ledger piece PATH P14 --parent NEW"
    end

    def test_the_commands_for_a_question_and_a_noticed_line_take_parent
        assert_includes pane("O1"), "ledger ask PATH O1 --parent NEW"
        assert_includes pane("Z3"), "ledger edit PATH Z3 --parent NEW"
    end

    def test_a_sent_entry_is_listed_and_locks_its_form
        act("re-parent", "P14", parent: "G2")
        html = pane("P14")

        assert_includes html, "Inbox entries (1)"
        assert_includes html, "sent, not filed"
        assert_includes html, "Re-parent sent, not filed"
    end

    def test_a_pane_changes_nothing
        before = [entries.length, @journal.db[:events].count]
        %w[G2 P4 O1 U1 Z3].each { pane(it) }

        assert_equal before, [entries.length, @journal.db[:events].count]
    end
end
