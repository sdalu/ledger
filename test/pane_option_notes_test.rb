# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"
require_relative "support/sends"

# The comments on options, moved from the cards page into the answer form
# of a question's pane (GET /l/ID/pane/ITEM): a box under each option (or
# each item of a question answered per item), the one an option asks for
# marked, a button that sends them as a comment on the question, and the
# form's fields filed as the server holds them (SayAnswer).
class PaneOptionNotesTest < ViewerTest
    include LedgerFixture
    include Sends

    def build_fixture
        super
        ledger("ask", "which host?", "--title", "Host", "--problem", "two",
               "--risk", "5/10 — meh", "--choices",
               "A = one; slow | B = two, say why in your comment; slow",
               "--recommend", "A, simple", "--no-picture", "words")
        ledger("ask", "take each?", "--title", "Items", "--problem", "two",
               "--risk", "5/10 — meh", "--items", "S1 | S2",
               "--choices", "A = as drawn; slow | B = drop it; slow",
               "--recommend", "S1 A, S2 B", "--no-picture", "words")
    end

    def setup
        super
        sign_in
    end

    def answer_form(id)
        https "/l/#{@lid}/pane/#{id}"
        last_response.body[%r{<form [^>]*data-form="answer".*?</form>}m]
    end

    def test_each_option_has_its_comment_box_under_it
        html = answer_form("O1")

        assert_equal ["note:A = one; slow", "note:B = two; slow"],
                     html.scan(/<textarea[^>]*name="(note:[^"]*)"/).flatten
        assert_equal 2, html.scan("<summary>Comment on ").length
        refute_includes html, "data-needs-note"
    end

    def test_an_option_asking_for_its_comment_is_marked_and_open
        html = answer_form("O2")
        asking = html[/<input[^>]*data-needs-note[^>]*>/]

        assert_includes asking, "B = two, say why in your comment; slow"
        assert_equal 1, html.scan("data-needs-note").length
        assert_includes html, "This option needs your comment"
    end

    def test_the_form_has_a_button_that_sends_the_comments_alone
        html = answer_form("O1")
        button = html[/<button[^>]*data-comment-only[^>]*>/]

        assert_includes button, 'type="submit"'
        assert_includes button, 'name="comment" value="1"'
        assert_includes html, 'data-required="choice"'
    end

    def test_an_answer_filed_from_the_form_carries_the_comment_its_pick_asks_for
        pick = "B = two, say why in your comment; slow"
        say([%w[ref O2], ["choice", pick], ["note:#{pick}", "because"],
             ["note:A = one; slow", "also"], %w[text why]])

        assert_equal 303, last_response.status
        assert_equal({ pick => "because", "A = one; slow" => "also" },
                     entries.last["notes"])
    end

    def test_the_comments_sent_alone_are_a_comment_on_the_question
        say([%w[ref O1], %w[comment 1], ["note:B = two; slow", "slower?"]])

        assert_equal({ "B = two; slow" => "slower?" }, entries.last["notes"])
        assert_equal true, entries.last["comment"]
    end

    def test_a_question_answered_per_item_picks_and_comments_per_item
        html = answer_form("O3")

        assert_includes html, 'data-required="picks"'
        assert_equal %w[pick:S1 pick:S1 pick:S2 pick:S2],
                     html.scan(/<input type="radio" name="(pick:[^"]*)"/)
                         .flatten
        assert_equal %w[note:S1 note:S2],
                     html.scan(/<textarea[^>]*name="(note:[^"]*)"/).flatten
        assert_empty html.scan('name="choice"')
    end

    def test_picks_and_notes_per_item_are_filed
        say([%w[ref O3], ["pick:S1", "A = as drawn; slow"],
             ["pick:S2", "B = drop it; slow"], ["note:S2", "this one?"]])

        assert_equal 303, last_response.status
        assert_equal({ "S1" => "A = as drawn; slow",
                       "S2" => "B = drop it; slow" }, entries.last["picks"])
        assert_equal({ "S2" => "this one?" }, entries.last["notes"])
    end
end
