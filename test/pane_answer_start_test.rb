# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"
require_relative "support/sends"

# Answer and start, moved from the question's card to the answer form of
# its pane: a second button naming the piece that builds the question
# (piece --builds), offered while it is the last open question that piece
# builds; it sends the answer, then the piece's start, two entries.
class PaneAnswerStartTest < ViewerTest
    include LedgerFixture
    include Sends

    PIECE = ["piece", "new", "--route", "sonnet, effort: low",
             "--awaits", "start", "--problem", "the lexer waits for a go",
             "--risk", "4/10 — a wrong lexer", "--no-picture",
             "no screen"].freeze

    def build_fixture
        super
        ledger(*PIECE, "--title", "write the lexer", "--plan",
               "the lexer the answer picks", "--builds", "O1")
    end

    def answer_form(id)
        sign_in
        https "/l/#{@lid}/pane/#{id}"
        last_response.body[%r{<form [^>]*data-form="answer".*?</form>}m]
    end

    def test_the_answer_form_offers_to_answer_and_start_the_piece
        html = answer_form("O1")
        button = html[%r{<button[^>]*data-start="P1"[^>]*>.*?</button>}m]

        assert_includes button, 'type="submit"'
        assert_includes button, "Answer and start P1"
        assert_includes html, "Answer</button>"
    end

    def test_a_question_whose_piece_builds_nothing_else_has_none
        ledger("ask", "which side?", "--title", "Side", "--problem", "two",
               "--risk", "5/10 — meh", "--choices",
               "C = up; slow | D = down; slow", "--recommend", "C, simple",
               "--no-picture", "words")

        refute_includes answer_form("O2"), "data-start"
    end

    def test_the_start_waits_for_the_last_open_question_the_piece_builds
        ledger("ask", "which side?", "--title", "Side", "--problem", "two",
               "--risk", "5/10 — meh", "--choices",
               "C = up; slow | D = down; slow", "--recommend", "C, simple",
               "--no-picture", "words")
        ledger("piece", "P1", "--builds", "O1,O2")

        refute_includes answer_form("O1"), "data-start"
        ledger("answer", "O1", "--decision", "A")

        assert_includes answer_form("O2"), 'data-start="P1"'
    end

    def test_the_answer_then_the_start_are_two_entries
        sign_in
        say([%w[ref O1], ["choice", "A = one; slow"]])
        say([%w[ref P1], %w[word start]])

        assert_equal([["O1", "A = one; slow"], %w[P1 start]],
                     entries.map { [it["ref"], it["choice"] || it["word"]] })
    end

    def test_the_page_script_sends_the_start_after_the_answer
        sign_in
        https "/l/#{@lid}"

        body = assembled(last_response.body)

        assert_includes body, "const startAfter = async id"
        assert_includes body, "word: 'start'"
    end
end
