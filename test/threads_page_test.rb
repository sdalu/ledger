# frozen_string_literal: true

require "test_helper"
require_relative "support/threads_page"

# A ledger's threads page, through the whole app: the route and the link
# to it, the header, the tabs and the data the script draws the views
# from.
class ThreadsPageTest < ViewerTest
    include ThreadsPageSupport

    TAB = %r{<a href="#(\w+)" data-view="\w+"[^>]*>(\w+) <kbd>(\d)</kbd>}

    def test_a_program_without_a_session_is_refused_the_page
        https "/l/#{@lid}/threads"

        assert_equal 401, last_response.status
    end

    def test_the_page_names_the_ledger_and_its_place
        body = page

        assert_predicate last_response, :ok?
        assert_includes body, %(<h1 class="visually-hidden">threads</h1>)
        assert_includes body, "threads/.claude/LEDGER.md"
        assert_includes body, 'data-page="threads"'
        assert_includes last_response.headers["Content-Type"], "text/html"
        assert_equal LedgerViewer::Headers::PAGE_CSP,
                     last_response.headers["Content-Security-Policy"]
    end

    def test_an_unknown_ledger_has_no_threads_page
        @signed ||= sign_in
        https "/l/0123456789/threads"

        assert_equal 404, last_response.status
    end

    def test_the_old_threads_address_leads_to_the_page
        @signed ||= sign_in
        https "/l/#{@lid}/threads"

        assert_equal 301, last_response.status
        assert_equal "/l/#{@lid}", last_response.headers["Location"]
    end

    def test_the_page_holds_the_band_the_pane_and_their_addresses
        body = page

        assert_includes body, 'id="thr-band"'
        assert_includes body, 'id="thr-pane"'
        assert_includes body, %(data-pane-url="/l/#{@lid}/pane/")
        assert_includes body, %(data-record-url="/l/#{@lid}/record")
        assert_includes body, %(data-say="/l/#{@lid}/say")
    end

    def test_the_record_tab_is_the_old_pages_record
        @signed ||= sign_in
        https "/l/#{@lid}/record"

        assert_predicate last_response, :ok?
        assert_includes last_response.body, "Done and on record"
        assert_includes last_response.body, "The ledger and its session"
    end

    def test_the_data_carries_the_band_and_its_revision
        band = document["band"]

        assert_equal %w[closing fails figures flight grant groups pickups refs
                        revoking sent waits waker],
                     band.keys.sort
        assert_includes band["flight"].map { it["id"] }, "P2"
        assert_match(/\A\w+/, document["rev"])
    end

    def test_a_tab_for_each_view_with_its_key
        assert_equal [%w[outline Outline 1], %w[map Map 2], %w[focus Focus 3],
                      %w[board Board 4], %w[answers Answers 5],
                      %w[record Record 6]],
                     page.scan(TAB)
    end

    def test_every_view_is_drawn_and_none_is_marked_coming
        body = page

        refute_includes body, "is-coming"
        refute_includes body, "Coming: this view is not drawn yet."
    end

    def test_the_geometry_of_the_map_and_the_board_precedes_the_script
        body = assembled(page)

        assert_operator body.index("globalThis.ThreadsLayout"), :<,
                        body.index("const root = document.getElementById")
    end

    def test_a_slot_for_the_freshness_stamp
        assert_includes page, "data-stamp-slot"
    end

    def test_the_data_holds_every_node_with_its_state_and_parent
        data = document
        nodes = data["nodes"].to_h { [it["id"], it] }

        assert_equal %w[P2 P2], data.values_at("here", "first")
        assert_equal %w[waiting G1], nodes["P4"].values_at("state", "parent")
        assert_equal "folding the rows, then the map", nodes["P2"]["next"]
        assert_includes nodes["G1"]["children"], "P2"
    end

    def test_a_title_cannot_close_the_data_element
        LedgerCommands.run(@journal, "noticed", @ledger, "</script><b>x</b>")

        refute_includes page, "</script><b>"
        assert_includes document["nodes"].map { it["title"] },
                        "</script><b>x</b>"
    end

    def test_the_data_does_not_change_with_the_clock
        assert_equal page[DATA, 1], page[DATA, 1]
    end
end
