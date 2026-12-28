# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"
require_relative "support/card_page"

# A piece's ties, one line under its head: P2 after P1, P3 obsoleted by
# P4. Each part is labelled in words, holds the codes of its items, which
# link to them and wear their state, and is left out when empty.
class TiesTest < ViewerTest
    include LedgerFixture
    include CardPage

    ROUTE = ["--route", "sonnet, effort: low"].freeze

    def build_fixture
        super
        ledger("piece", "new", *ROUTE, "--title", "write the lexer")
        ledger("piece", "new", *ROUTE, "--title", "write the parser",
               "--after", "P1")
        ledger("piece", "new", *ROUTE, "--title", "write the old tables")
        ledger("piece", "new", *ROUTE, "--title", "write the tables")
        ledger("piece", "P3", "--status", "obsolete", "--obsoleted-by", "P4")
    end

    def ties(anchor) = card(anchor)[%r{<p class="ties">.*?</p>}m].to_s

    # The part of a line labelled LABEL, linking to ID.
    def part(label, id) = %r{#{label}</span> <a [^>]*href="#outline/#{id}"}

    def test_a_piece_names_the_pieces_it_waits_for_and_those_waiting_on_it
        waits = ties("piece-P2")
        assert_match part("waits for", "P1"), waits
        refute_includes waits, "needed by"
        needed = ties("piece-P1")
        assert_match part("needed by", "P2"), needed
        refute_includes needed, "waits for"
    end

    def test_a_code_names_its_piece_and_wears_its_state
        line = ties("piece-P2")
        assert_includes line, '<a class="code is-unopened" ' \
                              'href="#outline/P1" data-code="P1" ' \
                              'aria-label="P1, write the lexer" ' \
                              'data-state="unopened" ' \
                              'data-title="write the lexer">'
    end

    def test_a_piece_and_its_successor_name_each_other
        assert_match part("obsoleted by", "P4"), ties("piece-P3")
        assert_match part("obsoletes", "P3"), ties("piece-P4")
    end

    def test_an_obsolete_piece_names_its_successor_in_its_ties
        assert_match part("obsoleted by", "P4"), ties("piece-P3")
    end

    def test_an_unsettled_wait_is_in_no_settled_colour_and_not_ready
        refute_includes ties("piece-P2"), "ready"
        refute_includes ties("piece-P2"), "is-done"
    end

    def test_a_ready_piece_leads_with_ready_and_its_settled_wait_is_muted
        ledger("piece", "new", *ROUTE, "--title", "write the spec",
               "--status", "verified", "--verified-by", "me",
               "--evidence", "it reads")
        ledger("piece", "new", *ROUTE, "--title", "write the manual",
               "--after", "P5")
        line = ties("piece-P6")
        assert_includes line, '<span class="tie-ready">ready —</span>'
        assert_match(%r{class="code is-done" href="#outline/P5"}, line)
    end

    def test_a_piece_without_ties_has_no_line
        ledger("piece", "new", *ROUTE, "--title", "write the docs")
        @page = nil
        assert_equal "", ties("piece-P5")
    end
end
