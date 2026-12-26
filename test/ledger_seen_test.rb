# frozen_string_literal: true

require "test_helper"
require_relative "support/threads_page"
require "ledger/ledger_seen"

# POST /l/ID/seen: the user's mark that a ledger has been seen, an outcome
# row of kind `threads`, rule `page.ledger-seen`, session the viewer's
# actor; never a ledger item, and read back per ledger.
class LedgerSeenTest < ViewerTest
    include ThreadsPageSupport

    def test_a_mark_is_an_outcome_row_with_the_viewers_actor
        before = events
        mark

        assert_equal 204, last_response.status
        assert_equal [["page.ledger-seen", nil, nil]], outcomes
        assert_match(/\Aviewer:/, seen_rows.get(:session))
        assert_equal before, events
    end

    def test_it_is_read_back_for_its_ledger_only
        mark
        id = seen_rows.get(:ledger_id)

        assert_equal seen_rows.get(:at), Ledger::LedgerSeen.at(@journal.db, id)
        assert_equal [id], Ledger::LedgerSeen.all(@journal.db).keys
    end

    def test_a_second_mark_is_the_one_read_back
        mark
        @journal.db[:outcomes].update(at: 1)
        mark
        id = seen_rows.get(:ledger_id)

        assert_operator Ledger::LedgerSeen.at(@journal.db, id), :>, 1
        assert_equal 2, seen_rows.count
    end

    def test_nothing_the_mark_does_writes_a_ledger_item
        before = @journal.db[:event_rows].count
        mark

        assert_equal before, @journal.db[:event_rows].count
    end

    def test_another_sessions_token_is_refused
        mark(token: "0" * 64)

        assert_equal 403, last_response.status
        assert_empty outcomes
    end

    def test_a_mark_from_another_site_is_refused
        mark(headers: { "HTTP_ORIGIN" => "https://evil.example" })

        assert_equal 403, last_response.status
        assert_empty outcomes
    end

    def test_a_mark_for_an_unknown_ledger_is_not_found
        body = URI.encode_www_form(token: page_token)
        https("/l/0123456789/seen", :post, body, form)

        assert_equal 404, last_response.status
    end

    private

    def mark(token: page_token, headers: {})
        @signed ||= sign_in
        body = URI.encode_www_form(token:)
        https("/l/#{@lid}/seen", :post, body, form.merge(headers))
    end

    def seen_rows = @journal.db[:outcomes].where(rule: "page.ledger-seen")
end
