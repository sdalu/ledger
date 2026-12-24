# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"
require_relative "support/card_page"

# A series word still waiting (`word --series`): the card of each piece it
# names says so under its head, a piece it does not name says nothing.
class SeriesCardTest < ViewerTest
    include LedgerFixture
    include MemoPage

    DONE = ["--route", "sonnet, effort: low", "--status", "verified",
            "--verified-by", "me", "--evidence", "it reads", "--problem",
            "not landed", "--risk", "3/10 — a stray file", "--no-picture",
            "no screen"].freeze

    def build_fixture
        super
        ["Land the parser", "Land the printer",
         "Land the tables"].each do |title|
            ledger("piece", "new", *DONE, "--title", title)
        end
        ledger("word", "--series", "P1 P2", "--word", "commit,push")
    end

    def test_each_piece_the_series_names_says_what_it_waits_for
        line = "Series word:</span> commit P1 P2, push — waiting for P1"

        assert_equal 2, page.scan(line).size
    end

    def test_a_piece_outside_the_series_says_nothing
        assert_equal 2, page.scan("Series word:").size
    end
end
