# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"

# One piece building two questions (piece --builds O1,O2): it is drawn
# on each open question's card, the button that starts it only on the
# last one open, and no id repeats on the page.
class BuildsSeveralTest < ViewerTest
    include LedgerFixture

    def build_fixture
        super
        ledger("ask", "which side?", "--title", "Which side", "--problem",
               "two", "--risk", "5/10 — meh", "--choices",
               "C = up; slow | D = down; slow", "--recommend", "C, simple",
               "--no-picture", "a choice of words")
        ledger("piece", "new", "--route", "sonnet, effort: low", "--awaits",
               "start", "--problem", "waits for a go", "--risk",
               "4/10 — a wrong lexer", "--no-picture", "no screen",
               "--title", "write the lexer", "--builds", "O1,O2")
    end

    def page
        sign_in
        https "/l/#{@lid}"
        last_response.body
    end

    def card(ref) = page[%r{<li[^>]* id="q-#{ref}".*?</li>}m]

    def test_each_open_question_draws_the_piece
        assert_includes card("O1"), 'id="builds-P1-O1"'
        assert_includes card("O2"), 'id="builds-P1-O2"'
    end

    def test_the_start_button_waits_for_the_last_open_question
        assert_match(/once O2 is answered too/, card("O1"))
        assert_match(/once O1 is answered too/, card("O2"))
        refute page.include?("Answer and start P1")

        ledger("answer", "O1", "--decision", "A")

        assert_includes card("O2"), "Answer and start P1"
        assert_includes card("O2"), 'data-start="P1"'
    end

    def test_no_id_repeats
        ids = page.scan(/\sid="([^"]+)"/).flatten

        assert_empty ids.tally.select { |_, n| n > 1 }.keys
    end
end
