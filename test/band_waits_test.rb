# frozen_string_literal: true

require "json"

require "test_helper"
require_relative "support/ledger_fixture"
require_relative "support/sends"

# The order and the risk filter of Waiting on you, moved from the cards
# page to the band's panel: the page's data (band.waits) gives each
# question to answer and word to send its risk rating and its place in the
# oldest-first order, which the panel's script sorts and filters by.
class BandWaitsTest < ViewerTest
    include LedgerFixture
    include Sends

    DATA = %r{<script type="application/json" data-threads-data>(.*?)</script>}m
    ROUTE = ["--route", "sonnet, effort: low"].freeze
    VERIFIED = ["--status", "verified", "--verified-by", "me", "--evidence",
                "suite green", "--problem", "the fix is not committed",
                "--risk", "7/10 — the fix waits",
                "--no-picture", "a wording change"].freeze

    def build_fixture
        super
        ledger("piece", "new", *ROUTE, "--title", "fix the reorder",
               *VERIFIED)
        ledger("piece", "P1", "--awaits", "commit")
    end

    def waits
        sign_in
        https "/l/#{@lid}"
        JSON.parse(last_response.body[DATA, 1]).dig("band", "waits")
    end

    def test_each_wait_carries_its_rating_and_its_place
        by_id = waits.to_h { [it["id"], it] }

        assert_equal %w[O1 P1], by_id.keys.sort
        assert_equal 5, by_id["O1"]["risk"]
        assert_equal 7, by_id["P1"]["risk"]
        assert_equal([0, 1], waits.map { it["at"] })
    end

    def test_each_wait_says_since_when_in_milliseconds
        waits.each do |wait|
            assert_kind_of Integer, wait["since"], wait["id"]
            assert_operator wait["since"], :>, 1_600_000_000_000
        end
    end

    def test_the_places_are_the_oldest_first_order_of_the_page
        ledgers = LedgerViewer::Ledgers.new(@journal)
        reading = LedgerViewer::Render::Reading.new(
            ledgers.read(ledgers.find(@lid))
        )

        assert_equal(reading.waiting_on_you.map { it["id"] },
                     waits.map { it["id"] })
    end

    def test_a_question_answered_is_no_longer_a_wait
        sign_in
        say([%w[ref O1], ["choice", "A = one; slow"]])

        assert_equal(%w[P1], waits.map { it["id"] })
    end
end
