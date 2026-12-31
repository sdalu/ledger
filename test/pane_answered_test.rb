# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"

# The pane of an answered question (GET /l/ID/pane/ITEM): a read-only
# block that shows the option the filed decision chose, marked, the options
# it did not, who answered and when, the user's words and the decision's
# code; the answer form of an open question is unchanged.
class PaneAnsweredTest < ViewerTest
    include LedgerFixture

    def build_fixture
        super
        ledger("ask", "which host?", "--title", "Host", "--problem", "two",
               "--risk", "5/10 — meh", "--choices",
               "C = one; slow | D = two; cheap", "--recommend", "C, simple",
               "--no-picture", "words")
        ledger("ask", "take each?", "--title", "Items", "--problem", "two",
               "--risk", "5/10 — meh", "--items", "header | footer",
               "--choices", "E = as drawn; slow | F = drop it; none",
               "--recommend", "header E, footer F", "--no-picture", "words")
    end

    def setup
        super
        sign_in
    end

    def pane(id)
        https "/l/#{@lid}/pane/#{id}"
        last_response.body
    end

    def answered(id)
        pane(id)[%r{<section[^>]*data-section="answered".*?</section>}m]
    end

    def rows(html) = html.scan(%r{<li.*?</li>}m)

    def test_the_chosen_option_comes_first_and_is_marked_in_words
        ledger("answer", "O2", "--decision", "\"D = two\" — it is cheaper")
        chosen, other = rows(answered("O2"))

        assert_includes chosen, 'class="is-chosen"'
        assert_includes chosen, "&#x2714; chosen"
        assert_includes chosen, "<b>D</b>"
        refute_includes other, "chosen"
    end

    def test_every_other_option_follows_with_effect_cost_and_recommendation
        ledger("answer", "O2", "--decision", "\"D = two\" — it is cheaper")
        other = rows(answered("O2")).last

        assert_includes other, "<b>C</b>"
        assert_includes other, "one"
        assert_includes other, "(cost: slow)"
        assert_includes other, "recommended"
    end

    def put(name)
        file = File.join(@dir, "pictures", name)
        FileUtils.mkdir_p(File.dirname(file))
        File.write(file, "<svg/>")
        file
    end

    def test_each_option_carries_its_picture_inside_its_box
        ledger("mockup", put("opt-c.svg"), "--question", "O2",
               "--choice", "C")
        ledger("mockup", put("opt-d.svg"), "--question", "O2",
               "--choice", "D")
        ledger("answer", "O2", "--decision", "\"D = two\"")
        chosen, other = rows(answered("O2"))

        assert_includes chosen, "opt-d.svg"
        assert_equal 1, other.scan("thr-shot").length
        assert_includes other, "opt-c.svg"
        assert_operator other.index("<b>C</b>"), :<, other.index("thr-shot")
    end

    def test_it_says_who_answered_when_and_in_which_words
        ledger("answer", "O2", "--decision", "\"D = two\" — it is cheaper")
        html = answered("O2")

        assert_includes html, "Answered by the user, "
        assert_match(/\d{4}-\d{2}-\d{2} \d{2}:\d{2}/, html)
        assert_includes html, "it is cheaper"
        assert_match(/Decision <a [^>]*data-code="X1"/, html)
    end

    def test_it_holds_nothing_to_send
        ledger("answer", "O2", "--decision", "\"D = two\"")
        html = answered("O2")

        assert_empty html.scan(/<(form|input|button|textarea|select)\b/)
        refute_includes pane("O2"), 'data-form="answer"'
    end

    def test_a_decision_that_names_no_option_marks_none_and_says_so
        ledger("answer", "O2", "--decision", "neither, wait for the release")
        html = answered("O2")

        refute_includes html, "is-chosen"
        assert_includes html, "does not say which option"
        assert_includes html, "neither, wait for the release"
        assert_equal 2, html.scan("<li>").length
    end

    def items_of(id)
        answered(id).split("<h4").drop(1).map { rows(it) }
    end

    def test_an_item_shows_its_pick_first_and_the_other_option
        ledger("answer", "O3", "--decision", "header = E; footer = F")
        lists = items_of("O3")

        labels = lists.map { |list| list.map { it[%r{<b>(.)</b>}, 1] } }

        assert_equal [%w[E F], %w[F E]], labels
        marks = lists.map { |list| list.map { it.include?("is-chosen") } }

        assert_equal [[true, false]] * 2, marks
    end

    def test_an_open_question_keeps_its_form_and_shows_no_answered_block
        html = pane("O1")

        assert_includes html, 'data-form="answer"'
        refute_includes html, 'data-section="answered"'
    end
end
