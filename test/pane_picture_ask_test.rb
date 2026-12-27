# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"
require_relative "support/sends"

# The request for a picture, moved from the cards page into the Pictures
# fold of the pane (GET /l/ID/pane/ITEM): offered on a question or a piece
# that has no picture, a line for the one asked and not filed in its place,
# nothing once a picture is placed.
class PanePictureAskTest < ViewerTest
    include LedgerFixture
    include Sends

    ROUTE = ["--route", "sonnet, effort: low"].freeze

    def pane(id)
        sign_in
        https "/l/#{@lid}/pane/#{id}"
        last_response.body
    end

    def fold(html) = html[%r{<details[^>]*data-key="pics".*?</details>}m]

    def test_a_question_without_a_picture_offers_the_request_in_its_fold
        html = fold(pane("O1"))

        assert_includes html, "Pictures (0)"
        refute_includes html[/<details[^>]*>/], " open"
        assert_includes html, 'data-form="picture" data-ref="O1"'
        assert_equal %w[any text svg screenshot page],
                     html.scan(/name="picture" value="(\w+)"/).flatten
        assert_includes html, 'name="text"'
    end

    def test_a_piece_without_a_picture_offers_it_too
        ledger("piece", "new", *ROUTE, "--title", "write the lexer")

        assert_includes fold(pane("P1")), 'data-form="picture" data-ref="P1"'
    end

    def test_the_form_files_the_request_and_the_fold_then_says_it_was_asked
        html = fold(pane("O1"))
        token = html[/name="token" value="([^"]*)"/, 1]
        say([%w[ref O1], %w[picture svg], ["text", "the two layouts"]],
            token:)

        assert_equal 303, last_response.status
        assert_equal %w[O1 svg], entries.first.values_at("ref", "picture")
        after = fold(pane("O1"))

        assert_includes after, "picture asked: N1"
        assert_includes after, "not read by the session yet"
        refute_includes after, 'data-form="picture"'
    end

    def test_a_question_with_a_picture_placed_offers_no_request
        place("pic.svg" => "<svg/>")
        html = fold(pane("O1"))

        assert_includes html, "Pictures (1)"
        assert_includes html[/<details[^>]*>/], " open"
        refute_includes html, 'data-form="picture"'
    end

    def test_a_note_item_has_no_pictures_fold
        refute fold(pane("O1")).nil?
        ledger("noticed", "an old rule may be unused")
        sign_in
        https "/l/#{@lid}/pane/Z1"

        assert_equal 200, last_response.status
        assert_nil fold(last_response.body)
    end
end
