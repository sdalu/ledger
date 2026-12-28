# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"
require_relative "support/sends"

# The tray, moved from the cards page to the pane and the band: a second
# button on the word and comment forms (hidden until the page's script,
# which holds the tray, shows it), and the staged items sent in one request
# by the band's Send all, as the pane's own fields (POST say-batch).
class PaneStageTest < ViewerTest
    include LedgerFixture
    include Sends

    ROUTE = ["--route", "sonnet, effort: low"].freeze
    VERIFIED = ["--status", "verified", "--verified-by", "me", "--evidence",
                "suite green", "--problem", "the fix is not committed",
                "--risk", "2/10 — the fix waits",
                "--no-picture", "a wording change"].freeze

    def build_fixture
        super
        ledger("piece", "new", *ROUTE, "--title", "write the lexer")
        ledger("piece", "new", *ROUTE, "--title", "fix the reorder",
               *VERIFIED)
        ledger("piece", "P2", "--awaits", "commit")
    end

    def pane(id)
        sign_in
        https "/l/#{@lid}/pane/#{id}"
        last_response.body
    end

    def stages(html) = html.scan(/<button[^>]*data-stage[^>]*>/)

    def test_a_word_form_has_a_second_button_that_stages_it
        html = pane("P2")
        form = html[%r{<form [^>]*data-form="word".*?</form>}m]

        assert_equal 1, stages(form).length
        assert_includes stages(form).first, 'type="button"'
        assert_includes stages(form).first, " hidden"
        assert_includes form, 'type="submit"'
    end

    def test_a_comment_on_a_question_or_a_planned_piece_stages_too
        assert_equal 1, stages(pane("O1")).length
        assert_equal 1, stages(pane("P1")).length
    end

    def test_a_note_to_the_session_cannot_be_staged
        sign_in
        https "/l/#{@lid}/pane/G1"

        assert_empty stages(last_response.body)
    end

    def test_an_answer_cannot_be_staged
        form = pane("O1")[%r{<form [^>]*data-form="answer".*?</form>}m]

        assert_empty stages(form)
    end

    def test_the_staged_fields_of_the_pane_are_sent_in_one_request
        items = [{ "ref" => "P2", "word" => "commit" },
                 { "ref" => "O1", "comment" => "1", "text" => "which?" },
                 { "ref" => "P1", "text" => "squash them" }]
        sign_in
        say([["items", JSON.generate(items)]], route: "say-batch")

        assert_equal 303, last_response.status
        assert_equal([%w[P2 commit], ["O1", nil], ["P1", nil]],
                     entries.map { it.values_at("ref", "word") })
        assert_equal 3, entries.length
    end

    def test_one_item_refused_files_none_and_names_it
        items = [{ "ref" => "P2", "word" => "commit" },
                 { "ref" => "P1", "text" => " " }]
        sign_in
        say([["items", JSON.generate(items)]], route: "say-batch")
        refused = JSON.parse(last_response.body)

        assert_equal 400, last_response.status
        assert_equal([1], refused["items"].map { it["item"] })
        assert_empty entries
    end

    def test_the_page_loads_the_scripts_and_the_style_of_the_moves
        sign_in
        https "/l/#{@lid}"
        body = assembled(last_response.body)

        assert_includes body, "window.ThreadsPane"
        assert_includes body, "const key = 'tray:'"
        assert_includes body, "const KEY = 'waiting-view'"
        assert_includes body, ".thr-staged-line"
    end
end
