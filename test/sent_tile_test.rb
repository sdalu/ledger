# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"
require_relative "support/sends"

# The Waiting-on-you tile and the next-step line say what was sent: an
# answer to a question, a word on a piece, or both, never "answers" for
# words.
class SentTileTest < ViewerTest
    include LedgerFixture
    include Sends

    PIECE = ["--route", "sonnet, effort: low", "--problem", "p",
             "--risk", "2/10 — none", "--plan", "go", "--no-picture",
             "a rename", "--status", "verified", "--verified-by", "me",
             "--evidence", "ok"].freeze

    def build_fixture
        ledger("new", *GOAL)
        ledger("piece", "new", *PIECE, "--title", "fix the header")
        ledger("piece", "P1", "--awaits", "commit")
        ledger("ask", "Which?", "--title", "Pick one", "--problem", "x",
               "--risk", "3/10 — y",
               "--choices", "A = one; none | B = two; none",
               "--recommend", "A, simplest", "--no-picture",
               "a choice of words")
    end

    def tile
        https "/l/#{@lid}/cards"
        last_response.body[%r{<nav class="tiles".*?</nav>}m]
    end

    def next_step
        last_response.body[%r{<[^>]*class="next-step".*?</\w+>}m]
    end

    def test_a_word_sent_is_a_word_not_an_answer
        sign_in
        say([%w[ref P1], %w[word commit]])

        assert_includes tile, "1 word sent"
        refute_includes tile, "answer"
    end

    def test_an_answer_sent_is_an_answer
        sign_in
        say([%w[ref O1], ["choice", "A = one; none"]])

        assert_includes tile, "1 answer sent"
        refute_includes tile, "word"
    end

    def test_both_are_counted_by_kind
        sign_in
        say([%w[ref O1], ["choice", "A = one; none"]])
        say([%w[ref P1], %w[word commit]])

        assert_includes tile, "1 answer and 1 word sent"
    end
end
