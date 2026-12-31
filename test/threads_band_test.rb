# frozen_string_literal: true

require "json"

require "test_helper"
require_relative "support/threads_page"

# The band of the ledger's page and the marks it counts: what the server
# hands the script (the entries sent and not filed, by item, and whether
# the waker is on, which is what follows the inbox), and the shell the
# band sits in: one band, one row of tabs, the rail, the pane, the legend
# behind its button.
class ThreadsBandTest < ViewerTest
    include ThreadsPageSupport

    def sent(*refs)
        entries = refs.map { { "ref" => it, "text" => "go" } }
        Ledger::Inbox.append(@journal, @ledger, entries,
                             actor: "viewer:test")
    end

    def band = document.fetch("band")

    def test_an_entry_sent_and_not_filed_is_counted_by_the_item_it_names
        sent("P4", "P4", "O1")

        assert_equal 3, band["sent"]
        assert_equal({ "P4" => 2, "O1" => 1 }, band["refs"])
    end

    def test_a_ledger_with_nothing_sent_has_no_marks
        assert_equal 0, band["sent"]
        assert_empty band["refs"]
    end

    def test_the_band_says_whether_the_waker_follows_the_inbox
        refute band["waker"]

        @journal.db[:ledgers].update(waker: 1)

        assert band["waker"]
    end

    def test_the_shell_has_one_band_one_tab_row_a_rail_and_a_pane
        html = page

        assert_equal 1, html.scan('class="band thr-band"').length
        assert_equal 1, html.scan('<nav class="thr-tabs"').length
        assert_includes html, '<aside class="rail" id="rail"'
        assert_includes html, 'id="thr-pane"'
        assert_includes html, 'data-split="pane"'
        assert_includes html, 'id="thr-context"'
    end

    def test_the_legend_is_behind_its_button_and_no_line_says_selected
        html = page

        assert_includes html, 'popovertarget="thr-legend"'
        assert_match(/<div class="legend-pop" id="thr-legend" popover>/, html)
        refute_includes html, "data-selbar"
        refute_includes html, "Selected:"
        refute_includes html, 'class="thr-why"'
    end

    def test_the_rail_is_drawn_from_the_model_with_the_ledger_and_what_it_owes
        html = page
        rail = html[%r{<aside class="rail".*?</aside>}m]
        model = JSON.parse(html[%r{data-rail-data[^>]*>(.*?)</script>}m, 1])

        assert_includes rail, 'data-rail-slot="minis"'
        assert_includes rail, 'data-rail-slot="full"'
        assert_includes model["rail"]["minis"], @lid
        assert_includes model["rail"]["queue"], @lid
    end

    def test_the_tabs_are_one_row_of_the_six_views
        names = page.scan(/<a href="#(\w+)" data-view="\w+"/).flatten

        assert_equal %w[outline map focus board answers record], names
    end
end
