# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"

# What a piece builds (piece --builds), moved from the question's card to
# the Record tab (a Builds fold) and to the piece's pane (a line of its
# evidence): each question it builds, open or answered.
class RecordBuildsTest < ViewerTest
    include LedgerFixture

    PIECE = ["piece", "new", "--route", "sonnet, effort: low",
             "--awaits", "start", "--problem", "the lexer waits for a go",
             "--risk", "4/10 — a wrong lexer", "--no-picture",
             "no screen"].freeze

    def build_fixture
        super
        ledger(*PIECE, "--title", "write the lexer", "--plan",
               "the lexer the answer picks", "--builds", "O1")
        ledger(*PIECE, "--title", "write the parser")
    end

    def body_of(path)
        sign_in
        https path
        last_response.body
    end

    # What a row says of the question it builds, O1, in OLD's state.
    def builds_code(state)
        Regexp.new(%(builds <a class="code[^"]*" href="#outline/O1"[^>]*>) \
                   "<span[^>]*>O</span><span[^>]*>1</span></a> #{state}")
    end

    def builds(html) = html[%r{<details[^>]*id="[^"]*builds".*?</details>}m]

    def test_the_record_tab_lists_the_piece_with_the_question_it_builds
        fold = builds(body_of("/l/#{@lid}/record"))

        assert_includes fold, "Builds (1)"
        assert_includes fold, "write the lexer"
        assert_match(builds_code("open"), fold)
        refute_includes fold, "write the parser"
    end

    def test_an_answered_question_is_said_answered
        ledger("answer", "O1", "--decision", "A = one")

        record = builds(body_of("/l/#{@lid}/record"))

        assert_match(builds_code("answered"), record)
    end

    def test_the_pane_says_it_in_a_line_of_the_pieces_evidence
        html = body_of("/l/#{@lid}/pane/P1")
        evidence = html[%r{<section[^>]*data-section="evidence".*?</section>}m]

        assert_includes evidence, "Builds"
        assert_match(%r{Builds <a[^>]*data-code="O1"[^>]*>.*?</a> open},
                     evidence)
    end

    def test_a_piece_that_builds_nothing_has_no_such_line
        refute_includes body_of("/l/#{@lid}/pane/P2"), "Builds"
    end

    def test_the_record_tab_no_longer_points_at_the_cards_page
        refute_includes body_of("/l/#{@lid}/record"), "cards"
    end
end
