# frozen_string_literal: true

require "test_helper"
require_relative "support/threads_page"

# The one thing the threads page sends: the note of a view or a card
# opened, an outcome row of kind `threads`, mechanism `page`, and never
# a ledger item.
class ThreadsNoteTest < ViewerTest
    include ThreadsPageSupport

    OPENED = %w[event view-opened].freeze

    def test_a_view_opened_is_an_outcome_row_of_the_page_mechanism
        before = events
        note([OPENED, %w[detail focus]])

        assert_equal 204, last_response.status
        assert_equal [["page.view-opened", nil, "focus"]], outcomes
        assert_equal before, events
    end

    def test_a_card_opened_names_the_thread
        note([%w[event card-opened], %w[ref P4], %w[detail piece]])

        assert_equal 204, last_response.status
        assert_equal [["page.card-opened", "P4", "piece"]], outcomes
    end

    def test_a_return_point_shown_is_the_return_points_mechanisms_event
        note([%w[event return-point-shown], %w[ref P4], %w[detail piece]])

        assert_equal 204, last_response.status
        assert_equal [["return-points.shown", "P4", "piece"]], outcomes
    end

    def test_a_return_point_shown_on_a_goal_is_kept_in_the_detail
        note([%w[event return-point-shown], %w[ref G2], %w[detail goal]])

        assert_equal [["return-points.shown", nil, "ref G2; goal"]], outcomes
    end

    def test_a_card_of_a_goal_is_kept_in_the_detail
        note([%w[event card-opened], %w[ref G1], %w[detail goal]])

        assert_equal [["page.card-opened", nil, "ref G1; goal"]], outcomes
    end

    def test_a_card_of_an_ask_is_kept_in_the_detail
        note([%w[event card-opened], %w[ref U3], %w[detail ask]])

        assert_equal [["page.card-opened", nil, "ref U3; ask"]], outcomes
    end

    def test_the_answers_view_opened_is_noted
        note([OPENED, %w[detail answers]])

        assert_equal [["page.view-opened", nil, "answers"]], outcomes
    end

    def test_nothing_the_page_says_writes_a_ledger_item
        before = @journal.db[:event_rows].count
        note([OPENED, %w[detail outline]])
        note([%w[event card-opened], %w[ref P1], %w[detail piece]])

        assert_equal before, @journal.db[:event_rows].count
    end

    def test_an_event_that_is_not_the_pages_is_refused
        note([%w[event mark-made], %w[detail x]])

        assert_equal 422, last_response.status
        assert_empty outcomes
    end

    def test_a_view_that_does_not_exist_is_refused
        note([OPENED, %w[detail nowhere]])

        assert_equal 422, last_response.status
        assert_empty outcomes
    end

    def test_a_card_of_no_thread_is_refused
        note([%w[event card-opened], %w[ref X1]])

        assert_equal 422, last_response.status
        assert_empty outcomes
    end

    def test_another_sessions_token_is_refused
        note([OPENED, %w[detail outline]], token: "0" * 64)

        assert_equal 403, last_response.status
        assert_empty outcomes
    end

    def test_a_note_from_another_site_is_refused
        note([OPENED, %w[detail outline]],
             headers: { "HTTP_ORIGIN" => "https://evil.example" })

        assert_equal 403, last_response.status
        assert_empty outcomes
    end

    def test_a_note_for_an_unknown_ledger_is_not_found
        token = page_token
        body = URI.encode_www_form(token:, event: "view-opened",
                                   detail: "outline")
        https("/l/0123456789/threads/seen", :post, body, form)

        assert_equal 404, last_response.status
    end
end
