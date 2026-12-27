# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"

# A question whose recommendation moved says so in its pane, in the answer
# form: the recommendation as ever, marked changed with the pick it
# replaced and the reason; a question never changed shows no such line.
class PaneRecommendChangedTest < ViewerTest
    include LedgerFixture

    def form
        sign_in
        https "/l/#{@lid}/pane/O1"
        last_response.body[%r{<form [^>]*data-form="answer".*?</form>}m]
    end

    def move
        ledger("ask", "O1", "--recommend", "B, two reads <better>",
               "--reason", "A needs the rxinfo & it is gone")
    end

    def test_a_question_never_changed_shows_no_changed_line
        refute_includes form, "rec-moved"
    end

    def test_a_changed_recommendation_is_marked_with_its_pick_and_reason
        move
        line = form[%r{<p class="rec-moved">.*?</p>}m]

        assert_includes line, '<span class="tag">changed</span>'
        assert_includes line, "moved from <strong>A</strong>"
        assert_includes line, "A needs the rxinfo &amp; it is gone"
    end

    def test_the_current_recommendation_is_the_one_marked_recommended
        move
        marked = form.scan(%r{<b>(\w)</b> <span class="thr-mtag">recommended})

        assert_equal [["B"]], marked
    end
end
