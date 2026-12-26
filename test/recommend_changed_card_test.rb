# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"

# A question whose recommendation moved says so on its card: the
# recommendation as ever, marked changed with the pick it replaced and
# the reason; a question never changed shows no such line.
class RecommendChangedCardTest < ViewerTest
    include LedgerFixture

    def card
        sign_in
        https "/l/#{@lid}/cards"
        last_response.body[%r{<li[^>]* id="q-O1".*?</li>}m]
    end

    def move
        ledger("ask", "O1", "--recommend", "B, two reads <better>",
               "--reason", "A needs the rxinfo & it is gone")
    end

    def test_a_question_never_changed_shows_no_changed_line
        refute_includes card, "rec-moved"
    end

    def test_a_changed_recommendation_is_marked_with_its_pick_and_reason
        move
        line = card[%r{<p class="rec-moved">.*?</p>}m]

        assert_includes line, '<span class="tag">changed</span>'
        assert_includes line, "moved from <strong>A</strong>"
        assert_includes line, "A needs the rxinfo &amp; it is gone"
    end

    def test_the_current_recommendation_is_the_one_marked_recommended
        move
        tagged = card.scan(%r{<strong>(\w)</strong>[^<]*<span class="tag">}m)

        assert_equal [["B"]], tagged
    end
end
