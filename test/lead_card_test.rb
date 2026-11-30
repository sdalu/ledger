# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"

# What opens a piece's card under its head: its Context paragraph, a
# Serves line spelling out each criterion it serves and the question
# whose answer led to it, then the fold, named Technical scope. On a card
# in flight, one waiting on a word and one on record; a card with none
# of these keeps its look.
class LeadCardTest < ViewerTest
    include LedgerFixture

    ROUTE = ["--route", "sonnet, effort: low"].freeze
    CONTEXT = ["--context", "the page loses its place on reload"].freeze
    SERVES = ["--for", "D2"].freeze
    ASK = ["--awaits", "start", "--problem", "waits for a go", "--risk",
           "4/10 — wrong", "--no-picture", "no screen"].freeze

    def build_fixture
        super
        ledger("criterion", "new", "--text", "the parser passes its suite")
        ledger("piece", "new", *ROUTE, *CONTEXT, *SERVES, *ASK, "--what",
               "scroll offset kept", "--title", "Keep the place",
               "--builds", "O1")
        ledger("answer", "O1", "--decision", "\"A = one\" — simple")
        more_pieces
    end

    def more_pieces
        ledger("piece", "new", *ROUTE, *CONTEXT, *SERVES, "--problem", "open",
               "--what", "the tables", "--title", "Draw the tables")
        ledger("piece", "new", *ROUTE, *CONTEXT, *SERVES, "--title",
               "Settle the grammar", "--status", "verified",
               "--verified-by", "me", "--evidence", "it reads")
        ledger("piece", "new", *ROUTE, "--title", "Plain one", "--what",
               "nothing tied", "--status", "out", "--session", "s1")
    end

    def page
        @page ||= begin
            sign_in
            https "/l/#{@lid}"
            last_response.body
        end
    end

    def card(anchor)
        from = page.index(%(id="#{anchor}")) or flunk("no #{anchor}")
        page[from...(page.index('<li class="is-', from) || page.length)]
    end

    def assert_lead(anchor, chosen: false)
        html = card(anchor)

        assert_includes html, "Context:</span> the page loses its place"
        assert_includes html, 'Serves</span><span class="serve-list">'
        assert_includes html, '<span class="serve"><a class="id-link" ' \
                              'href="#crit-D2">'
        assert_includes html, "the parser passes its suite"
        assert_equal chosen, html.include?("chosen in")
        context = html.index('class="context"')

        assert_operator context, :<, html.index('class="serves"')
    end

    def test_a_card_in_flight_leads_with_context_then_serves_then_the_fold
        html = card("piece-P2")
        assert_lead("piece-P2")

        assert_operator html.index('class="serves"'), :<,
                        html.index('<details class="covers">')
        assert_includes html, "<summary>Technical scope</summary>"
        refute_includes html, "What it covers"
    end

    def test_a_card_waiting_on_a_word_says_the_question_that_chose_it
        assert_lead("p-P1", chosen: true)
        assert_match(/chosen in <a [^>]*href="#dec-\d+".*?: Which one/,
                     card("p-P1"))
        assert_includes card("p-P1"), "<summary>Technical scope</summary>"
    end

    def test_a_card_on_record_leads_the_same_way
        html = card("piece-P3")

        assert_includes html, "Context:</span> the page loses its place"
        assert_includes html, "the parser passes its suite"
    end

    def test_a_card_with_none_of_them_keeps_its_look
        html = card("piece-P4")

        refute_includes html, "Context:"
        refute_includes html, "Serves"
        assert_includes html, "<summary>Technical scope</summary><p " \
                              'class="detail">nothing tied</p>'
    end
end
