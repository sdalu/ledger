# frozen_string_literal: true

require "test_helper"
require_relative "support/pane_page"

# The forms of the pane other than the tree actions, as the page's script
# posts them: each form of the fragment, filled as a user would, files one
# entry in the ledger's inbox, and the pane then shows it as sent and not
# filed, without its form. The tree actions are the next file's.
class ThreadsPaneFormsTest < ViewerTest
    include PanePage

    # Posts `markup` filled with `fields`; the one entry it filed.
    def file(markup, fields = [])
        before = sent.length
        post_form(markup, fields)

        assert_equal 303, last_response.status
        assert_equal before + 1, sent.length, "one entry per form"
        sent.last
    end

    def test_a_comment_form_files_a_comment_on_a_planned_piece
        entry = file(form_of(pane("P1"), 'data-form="comment"'),
                     [["text", "squash them"]])

        assert_equal ["P1", "squash them"], entry.values_at("ref", "text")
    end

    def test_a_comment_on_an_item_that_takes_none_is_a_note_naming_it
        markup = form_of(pane("Z3"), 'data-form="comment"')

        assert_includes markup, 'data-prefix="On Z3: "'
        assert_nil hidden(markup).assoc("ref")
    end

    def test_an_answer_form_files_the_choice_and_the_words
        markup = form_of(pane("O1"), 'data-form="answer"')
        choice = markup[/name="choice" value="([^"]*)"/, 1]
        entry = file(markup, [["choice", choice], %w[text because]])

        assert_equal ["O1", choice, "because"],
                     entry.values_at("ref", "choice", "text")
    end

    def test_a_word_form_files_the_word
        markup = form_of(pane("P4"), 'data-form="word"')
        entry = file(markup)

        assert_equal %w[P4 other], entry.values_at("ref", "word")
        assert_empty forms(pane("P4"), 'data-form="word"')
    end

    def test_a_mark_read_form_files_a_read
        entry = file(form_of(pane("U1"), 'data-form="read"'))

        assert_equal ["U1", true], entry.values_at("ref", "read")
        assert_empty forms(pane("U1"), 'data-form="read"')
    end

    def test_a_second_send_of_the_same_thing_is_refused
        markup = form_of(pane("U1"), 'data-form="read"')
        file(markup)
        post_form(markup)

        assert_equal 409, last_response.status
        assert_equal 1, sent.length
    end

    def test_a_send_goes_back_to_the_page_it_was_sent_from
        say([["text", "a note"]])

        assert_equal "/l/#{@lid}#inbox", last_response.headers["Location"]
        say([%w[text another]],
            headers: { "HTTP_REFERER" => "https://localhost/l/#{@lid}/cards" })

        assert_equal "/l/#{@lid}/cards#inbox",
                     last_response.headers["Location"]
    end
end
