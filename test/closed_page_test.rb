# frozen_string_literal: true

require "test_helper"
require_relative "support/closed_ledgers"

# The list of closed ledgers at /closed, and a ledger's read-only page
# at /closed/L<n> (its row id): the banner, no form and no control that
# posts, and the live page left as it was.
class ClosedPageTest < ViewerTest
    include ClosedLedgers

    BANNER = /<p class="closed-banner( is-abandoned)?" role="status">/

    def test_a_program_without_a_session_is_refused
        https "/closed"

        assert_equal 401, last_response.status
        https "/closed/#{gamma}"

        assert_equal 401, last_response.status
    end

    def test_the_list_has_every_closed_ledger_the_last_closed_first
        finish_delta
        body = closed("/closed")

        assert_equal [delta, gamma], listed(body)
        assert_includes body, "Port the parser"
        assert_read_only(body)
    end

    def test_a_row_says_the_project_the_day_how_and_the_criteria_met
        finish_delta
        body = closed("/closed")
        gone = body[%r{<tr class="is-fail">.*?</tr>}m]
        done = body[%r{<tr class="is-done">.*?</tr>}m]

        assert_match(%r{<td>gamma</td><td>\d{4}-\d\d-\d\d</td>}, gone)
        assert_match(%r{state">abandoned</td><td>0/1</td>}, gone)
        assert_match(%r{<td>delta</td><td>\d{4}-\d\d-\d\d</td>}, done)
        assert_match(%r{state">finished</td><td>1/1</td>}, done)
    end

    def test_the_list_does_not_hold_a_live_ledger
        body = closed("/closed")

        assert_equal [gamma], listed(body)
        refute_includes body, "alpha"
    end

    def test_the_index_links_to_the_list
        assert_includes closed("/"), '<a href="/closed">Closed ledgers</a>'
    end

    def test_an_abandoned_ledger_is_drawn_read_only_under_its_banner
        body = closed("/closed/#{gamma}")

        assert_match(%r{#{BANNER}Closed \d{4}-\d\d-\d\d, abandoned</p>}, body)
        assert_includes body, "<h1>gamma</h1>"
        assert_includes body, "port the lexer"
        assert_includes body, "abandoned with the ledger"
        assert_read_only(body)
    end

    def test_a_finished_ledger_is_drawn_read_only_under_its_banner
        finish_delta
        body = closed("/closed/#{delta}")

        assert_match(%r{#{BANNER}Closed \d{4}-\d\d-\d\d, finished</p>}, body)
        refute_includes drawn(body), "is-abandoned"
        assert_includes body, "<h1>delta</h1>"
        refute_includes body, "Ready for"
        assert_read_only(body)
    end

    def test_a_ledger_with_a_live_one_at_its_address_is_told_apart
        LedgerCommands.run(@journal, "new", @ledger, *GOAL)

        assert_includes closed("/l/#{@lid}/cards"), %(action="/l/#{@lid}/say")
        assert_read_only(closed("/closed/#{gamma}"))
    end

    def test_the_live_page_is_not_read_only
        lid = Digest::SHA1.hexdigest(Fixture.alpha(@dir))[0, 10]
        body = closed("/l/#{lid}/cards")

        assert_includes body, "<form"
        assert_includes body, "Leave a note"
        assert_includes body, 'data-page="ledger"'
        refute_includes body, 'data-page="closed"'
    end
end
