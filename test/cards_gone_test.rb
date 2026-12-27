# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"
require_relative "support/sends"

# The cards page is gone: no route, and no send or switch goes back to it,
# whatever page it came from.
class CardsGoneTest < ViewerTest
    include LedgerFixture
    include Sends

    # The address the page was served at.
    def gone = File.join("/l", @lid, "cards")

    def test_the_route_is_not_found
        sign_in
        https gone

        assert_equal 404, last_response.status
    end

    def test_a_send_from_that_address_goes_back_to_the_ledger_page
        sign_in
        say([%w[ref O1], ["choice", "A = one; slow"]],
            headers: { "HTTP_REFERER" => "https://localhost#{gone}" })

        assert_equal 303, last_response.status
        assert_equal "/l/#{@lid}#q-O1", last_response.headers["Location"]
    end

    def test_the_waker_switch_goes_back_to_the_ledger_page_too
        sign_in
        body = URI.encode_www_form([["token", token], %w[waker off]])
        https("/l/#{@lid}/waker", :post, body,
              form.merge("HTTP_REFERER" => "https://localhost#{gone}"))

        assert_equal 303, last_response.status
        refute_includes last_response.headers["Location"], "cards"
    end
end
