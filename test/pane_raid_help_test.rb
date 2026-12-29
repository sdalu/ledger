# frozen_string_literal: true

require "test_helper"
require_relative "support/card_page"
require_relative "support/ledger_fixture"

# The help mark after the RAID label of an item's pane: a button that opens
# a popover saying what the letters stand for, and nothing else.
class PaneRaidHelpTest < ViewerTest
    include LedgerFixture
    include CardPage

    HELP = "Risks, Assumptions, Issues and Dependencies"

    def setup
        super
        ledger("piece", "new", "--title", "write the parser", "--route",
               "sonnet, effort: low", "--risk", "7/10 — ambiguous")
    end

    def label(html) = html[%r{<dt>RAID.*?</dt>}m].to_s

    def test_the_label_carries_a_help_button_naming_its_popover
        dt = label(card("piece-P1"))

        assert_includes dt, '<button type="button" class="help-mark"'
        assert_includes dt, 'popovertarget="raid-help"'
        assert_includes dt, 'aria-label="What RAID means"'
        assert_includes dt, 'aria-expanded="false"'
    end

    def test_the_popover_says_the_expansion_and_only_that
        dt = label(card("piece-P1"))

        assert_includes dt, %(popover>#{HELP}</span>)
        assert_equal HELP, dt[%r{popover>(.*?)</span>}m, 1]
    end

    def test_the_question_label_carries_it_too
        assert_includes label(card("q-O1")), 'popovertarget="raid-help"'
    end

    def test_an_item_without_a_raid_row_has_no_mark
        refute_includes card("g-G1"), "raid-help"
    end

    def test_the_page_legend_has_a_raid_row_saying_the_expansion
        sign_in
        https "/l/#{@lid}"
        legend = last_response.body[%r{<dl class="thr-defs-list">.*?</dl>}m]

        assert_includes legend, "<dt>RAID</dt><dd>#{HELP}</dd>"
    end
end
