# frozen_string_literal: true

require "json"

require "test_helper"
require_relative "support/ledger_fixture"
require_relative "support/sends"

# Ready to close and Not yet, moved from the cards page to the band's
# Waiting on you panel: the page's data (band.closing) says, once every
# criterion is marked and nothing is in flight or open, that the ledger is
# ready for `bin/ledger close`, or what still holds it.
class BandClosingTest < ViewerTest
    include LedgerFixture
    include Sends

    DATA = %r{<script type="application/json" data-threads-data>(.*?)</script>}m

    def closing
        sign_in
        https "/l/#{@lid}"
        JSON.parse(last_response.body[DATA, 1]).dig("band", "closing")
    end

    def finish
        ledger("answer", "O1", "--decision", "\"A = one\" — simple")
        ledger("criterion", "D1", "--met", "seen")
    end

    def test_a_ledger_with_a_question_open_says_nothing
        assert_nil closing
    end

    def test_a_done_ledger_says_ready_with_nothing_pending
        finish
        found = closing

        assert_equal true, found["ready"]
        assert_includes found["said"], "Ready for bin/ledger close."
    end

    def test_a_done_ledger_with_an_entry_pending_names_it_not_ready
        finish
        sign_in
        say([%w[ref], %w[text later]])
        found = closing

        assert_equal false, found["ready"]
        assert_equal "Not yet: an entry from you waits to be filed (N1).",
                     found["said"]
    end

    def test_the_panel_script_says_it
        sign_in
        https "/l/#{@lid}"

        assert_includes assembled(last_response.body), "thr-closing"
    end
end
