# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"

# The index queue's order and filter, which are the ledger page's: each
# row carries its rating and its place in the oldest-first order, draws
# the same risk meter, and the control sits above the queue, under the
# ledgers' table.
class IndexQueueViewTest < ViewerTest
    include LedgerFixture

    HOUR = 3_600_000
    TITLES = ["The tool name", "The tool timing"].freeze
    # A row's band and its meter, up to the end of "risk N/10".
    METER = %r{<span class="risk-band (is-\w+)">(.*?)/10</span></span>}m

    # O1 (risk 8) asked two hours ago, O2 (risk 3) one: O1 leads.
    def build_fixture
        at(3) { ledger("new", *GOAL) }
        at(2) { ledger("ask", *question(1, 8)) }
        at(1) { ledger("ask", *question(2, 3)) }
    end

    def test_each_row_carries_its_rating_and_place
        rows = queue.scan(/<li [^>]*data-wait-order[^>]*>/)

        assert_equal 2, rows.length
        assert_match(/data-risk="8" data-wait-order="0"/, rows[0])
        assert_match(/data-risk="3" data-wait-order="1"/, rows[1])
    end

    def test_each_row_draws_the_ledger_pages_meter
        meters = queue.scan(METER)

        assert_equal %w[is-high is-low], meters.map(&:first)
        lit = meters.map { it.last.scan("is-on").length }

        assert_equal [8, 3], lit
        assert_includes queue, 'aria-label="risk 8 out of 10"'
        refute_includes queue, " · risk 8/10"
    end

    def test_the_control_is_the_ledger_pages_own
        control = queue[%r{<div class="waiting-view"[^>]*>.*?</div>}m]

        assert_match(/\A<div class="waiting-view" hidden>/, control)
        assert_equal %w[oldest risk], values(control, "view-order")
        assert_equal %w[all 4 7], values(control, "view-show")
    end

    def test_the_ledgers_table_comes_before_the_queue
        body = page
        table = body.index('<section class="ledgers">')
        waiting = body.index('<section class="index-queue">')

        assert table
        assert_operator table, :<, waiting
        assert_operator body.index('<ol class="queue">'), :>, waiting
    end

    # A row with no rating carries none: the filter hides it and the
    # script counts it apart from the rated ones it hides.
    def test_an_unrated_row_carries_no_rating_and_no_meter
        unrate("The tool timing")

        row = queue[%r{<li [^>]*data-key="q:#{@lid}:q-O2".*?</li>}m]

        assert_match(/ data-wait-order="1"/, row)
        refute_match(/data-risk/, row)
        refute_includes row, "rating"
    end

    private

    def values(html, name)
        html.scan(/name="#{name}" value="(\w+)"/).flatten
    end

    def page
        sign_in
        https "/"
        last_response.body
    end

    def queue = page[%r{<section class="index-queue">.*?</section>}m]

    def question(number, risk)
        ["which #{number}?", "--title", TITLES.fetch(number - 1),
         "--problem", "two", "--risk", "#{risk}/10 — meh",
         "--choices", "A = one #{number}; none | B = two #{number}; none",
         "--recommend", "A, simple",
         "--no-picture", "a choice of words"]
    end

    def unrate(title)
        @journal.db[:questions].where(title:)
                .update(risk: "not rated", risk_rating: nil)
    end

    def at(hours, &)
        moment = Ledger::Write.now - (hours * HOUR)
        clock = Ledger::Write.method(:now)
        Ledger::Write.define_singleton_method(:now) { moment }
        yield
    ensure
        Ledger::Write.define_singleton_method(:now, clock)
    end
end

# Nothing waiting leaves the control out: there is nothing to order.
class IndexQueueEmptyViewTest < ViewerTest
    include LedgerFixture

    def build_fixture = ledger("new", *GOAL)

    def test_an_empty_queue_has_no_control
        sign_in
        https "/"

        assert_includes last_response.body, "Nothing waits on you."
        refute_includes last_response.body, '<div class="waiting-view"'
    end
end
