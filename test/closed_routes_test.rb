# frozen_string_literal: true

require "test_helper"
require_relative "support/closed_ledgers"

# What surrounds a closed ledger's page: what is not found, what is
# refused, its links page, its pictures under a key, and a script that
# does not follow the page.
class ClosedRoutesTest < ViewerTest
    include ClosedLedgers

    SCRIPT = [
        "const closedPage = document.body.dataset.page === 'closed'",
        "if (!closedPage) setTimeout(poll, 3000)",
        "window.EventSource && !closedPage",
        "if (!closedPage) setInterval(keepKeys, 5000)"
    ].freeze

    def test_a_live_ledger_and_an_unknown_one_are_not_found
        sign_in
        ["/closed/#{alpha}", "/closed/L999", "/closed/L0", "/closed/L1x",
         "/closed/#{alpha}/why/P1", "/closed/L999/why/P1",
         "/closed/#{gamma}/why/P99"].each do |path|
            https path

            assert_equal 404, last_response.status, path
        end
    end

    def test_a_ledger_has_no_page_under_its_url_id
        LedgerCommands.run(@journal, "new", @ledger, *GOAL)
        sign_in
        https "/closed/#{@lid}"

        assert_equal 404, last_response.status
    end

    def test_a_post_to_a_closed_ledgers_address_is_refused
        sign_in
        body = URI.encode_www_form(token: "x", ref: "O1", text: "late")
        env = { "CONTENT_TYPE" => "application/x-www-form-urlencoded",
                "HTTP_ORIGIN" => "https://localhost" }
        ["/closed/#{gamma}", "/closed/#{gamma}/say", "/l/#{gamma}/say",
         "/closed"].each do |path|
            https(path, :post, body, env)

            assert_includes [403, 404, 405], last_response.status, path
        end
        assert_empty @journal.db[:inbox_entries].all
    end

    def test_the_links_page_is_read_only_and_stays_among_the_closed
        body = closed("/closed/#{gamma}/why/P1")

        assert_includes body, %(id="links-title">Why )
        assert_includes body, '<a href="/closed">Closed ledgers</a>'
        assert_includes body, %(href="/closed/#{gamma}#piece-P1")
        refute_includes body, 'href="/l/'
        assert_read_only(body)
    end

    def test_the_ledger_page_links_to_its_links_page_among_the_closed
        body = closed("/closed/#{gamma}")

        assert_includes body, %(href="/closed/#{gamma}/why/P1")
        refute_includes body, 'href="/l/'
    end

    def test_a_picture_of_a_closed_ledger_is_served_to_a_session
        closed("/")
        https "/m/#{gamma}/pic.svg"

        assert_equal "<svg/>", last_response.body
        https "/m/#{alpha}/pic.svg"

        assert_equal 404, last_response.status
    end

    def test_a_key_is_good_for_the_ledger_it_was_issued_for
        key = LedgerViewer::MockupToken.issue(Fixture::SECRET, gamma)
        clear_cookies
        https "/m/k/#{key}/#{gamma}/pic.svg"

        assert_predicate last_response, :ok?
        assert_equal "<svg/>", last_response.body
        https "/m/k/#{key}/#{delta}/pic.svg"

        assert_equal 404, last_response.status
    end

    def test_the_script_does_not_follow_a_closed_page
        url = closed("/closed/#{gamma}")[
            %r{<script src="(/assets/viewer\.\h{16}\.js)">}, 1
        ]

        refute_nil url
        https url
        SCRIPT.each { assert_includes last_response.body, it }
    end
end
