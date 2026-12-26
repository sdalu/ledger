# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"
require_relative "support/sends"

# An answer takes a pick, and the comment its pick asks for; what is
# written on the options without a pick goes as a comment on the
# question, notes and all. The page's script helps, the server holds.
class OptionCommentsTest < ViewerTest
    include LedgerFixture
    include Sends

    def build_fixture
        super
        ledger("ask", "which host?", "--title", "Host", "--problem", "two",
               "--risk", "5/10 — meh",
               "--choices",
               "A = one; slow | B = two, say why in your comment; slow",
               "--recommend", "A, simple", "--no-picture", "words")
        ledger("ask", "take each?", "--title", "Items", "--problem", "two",
               "--risk", "5/10 — meh", "--items", "S1 | S2",
               "--choices", "A = as drawn; slow | B = drop it; slow",
               "--recommend", "S1 A, S2 B", "--no-picture", "words")
    end

    def test_an_answer_with_no_pick_is_refused_naming_the_question
        sign_in
        say([%w[ref O1], ["text", "why not both?"]])

        assert_equal 400, last_response.status
        assert_includes last_response.body, "O1 has no choice picked"
        assert_empty entries
    end

    def test_an_answer_with_no_pick_is_refused_even_with_option_notes
        sign_in
        say([%w[ref O1], ["note:A = one; slow", "a word on A"]])

        assert_equal 400, last_response.status
        assert_empty entries
    end

    def test_a_per_item_answer_with_no_pick_is_refused
        sign_in
        say([%w[ref O3], ["note:S1", "a word on S1"]])

        assert_equal 400, last_response.status
        assert_includes last_response.body, "O3 has no choice picked"
        assert_empty entries
    end

    def test_a_pick_asking_for_a_comment_is_refused_without_it
        sign_in
        say([%w[ref O2], ["choice", "B = two, say why in your comment; slow"]])

        assert_equal 400, last_response.status
        assert_includes last_response.body, "needs its comment"
        assert_empty entries
    end

    def test_a_pick_asking_for_a_comment_is_filed_with_it
        sign_in
        pick = "B = two, say why in your comment; slow"
        say([%w[ref O2], ["choice", pick], ["note:#{pick}", "because"]])

        assert_equal 303, last_response.status
        assert_equal({ pick => "because" }, entries.last["notes"])
    end

    def test_a_pick_not_asking_for_one_needs_no_comment
        sign_in
        say([%w[ref O2], ["choice", "A = one; slow"]])

        assert_equal 303, last_response.status
    end

    def test_a_comment_carries_the_option_notes_and_no_pick
        sign_in
        say([%w[ref O1], %w[comment 1], ["choice", "A = one; slow"],
             ["note:A = one; slow", "cheaper?"],
             ["note:B = two; slow", "slower?"],
             ["text", "overall"]])

        assert_equal 303, last_response.status
        assert_equal({ "id" => "N1", "ref" => "O1", "comment" => true,
                       "notes" => { "A = one; slow" => "cheaper?",
                                    "B = two; slow" => "slower?" },
                       "text" => "overall" }, entries.first.except("at"))
    end

    def test_a_comment_of_option_notes_alone_is_filed
        sign_in
        say([%w[ref O1], %w[comment 1], ["note:B = two; slow", "slower?"]])

        assert_equal 303, last_response.status
        assert_equal({ "B = two; slow" => "slower?" }, entries.first["notes"])
    end

    def test_a_comment_of_item_notes_carries_them
        sign_in
        say([%w[ref O3], %w[comment 1], ["note:S2", "this one?"]])

        assert_equal({ "S2" => "this one?" }, entries.first["notes"])
    end

    def test_a_comment_with_nothing_written_is_refused
        sign_in
        say([%w[ref O1], %w[comment 1]])

        assert_equal 400, last_response.status
        assert_empty entries
    end

    def test_the_form_offers_clear_buttons_and_a_standing_status
        sign_in
        https "/l/#{@lid}/cards"
        card = last_response.body[%r{<li[^>]* id="q-O1".*?</li>}m]

        assert_match(/<button type="button" class="a-clear-choice" hidden>/,
                     card)
        assert_includes card, 'class="visually-hidden say-status" ' \
                              'role="status"'
        assert_equal %w[S1 S2], last_response.body.scan(
            /aria-label="Clear choice for (\w+)"/
        ).flatten
    end
end
