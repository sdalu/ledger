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
        assert_includes body, "<h1>Threads"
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

    def test_the_ledger_page_links_to_it
        @signed ||= sign_in
        https "/l/#{@lid}"

        assert_includes last_response.body, %(<a href="/l/#{@lid}/threads">)
    end

    def test_a_tab_for_each_view_with_its_key
        assert_equal [%w[outline Outline 1], %w[map Map 2], %w[focus Focus 3],
                      %w[board Board 4], %w[answers Answers 5]],
                     page.scan(TAB)
    end

    def test_only_the_answers_view_is_marked_coming_in_the_tabs
        tabs = page.scan(/<a [^>]*is-coming[^>]*>/)

        assert_equal 1, tabs.length
        assert_includes tabs.first, 'aria-disabled="true"'
        assert_includes tabs.first, 'tabindex="-1"'
        assert_includes tabs.first, 'title="Answers: coming"'
    end

    def test_the_view_not_drawn_yet_says_so
        assert_equal 1, page.scan("Coming: this view is not drawn yet.").length
    end

    def test_the_geometry_of_the_map_and_the_board_precedes_the_script
        body = page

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
