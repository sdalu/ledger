# frozen_string_literal: true

require "test_helper"
require_relative "support/closed_ledgers"
require_relative "support/index_fixture"
require_relative "support/thread_readings"

# One tip, with one content, for every item code, clickable or inert, on
# every page: the codes of the server's pages (Render::ItemCode) and of
# the script's (public/item_code.js) carry the same data attributes, from
# which the script draws the tip, and the facts they carry (CodeFacts) are
# the tree's. The tip itself is the browser checks' (item_codes.cjs).
class CodeTipTest < ViewerTest
    include ThreadReadings
    include IndexFixture

    CODES = LedgerViewer::Render::ItemCode
    FACTS = LedgerViewer::Render::CodeFacts
    PUBLIC = File.join(__dir__, "..", "public")
    TIME = Time.utc(2026, 12, 24, 12, 30)

    def test_no_tip_hook_or_page_tip_is_left_in_the_scripts
        found = Dir[File.join(PUBLIC, "*.js")].select do |file|
            File.read(file, encoding: "UTF-8").match?(/tipOf|hintHTML/)
        end

        assert_empty(found.map { File.basename(it) })
        refute_includes File.read(File.join(PUBLIC, "item_code.js")), "tipOf"
    end

    SAID = { state: "waiting", title: "the title", reason: "your answer",
             next_step: "answer it", touched: TIME.iso8601(3), risk: 4,
             plan: "do the thing" }.freeze
    WORK = { "plan" => "#{"a" * 90}\nsecond line", "assessments" => [],
             "risk" => { "rating" => 6, "text" => "6/10 — x" } }.freeze

    NAMES = %w[code state title reason next touched risk plan].freeze

    def test_a_link_and_an_inert_code_carry_the_same_data
        link = CODES.html("O3", **SAID)
        inert = CODES.html("O3", inert: true, **SAID)

        assert_equal data_of(link), data_of(inert)
        assert_equal NAMES.sort, data_of(inert).keys.map { it[5..] }.sort
        assert_includes inert, %(data-touched="2026-12-24T12:30:00.000Z")
        refute_match(/href|aria-label/, inert)
    end

    def test_an_inert_code_is_a_span_with_no_target
        html = CODES.html("O3", state: "waiting", inert: true)

        assert_equal <<~HTML.tr("\n", ""), html
            <span class="code is-waiting" data-code="O3"
             data-state="waiting"><span class="l">O</span><span
             class="n">3</span></span>
        HTML
    end

    def test_what_a_code_lacks_is_not_written
        html = CODES.html("P1", state: "live", inert: true)

        assert_equal %w[data-code data-state], data_of(html).keys
    end

    def test_the_facts_of_a_piece_are_its_state_and_its_work_risk_and_plan
        facts = FACTS.of(tree_with(piece("P1", "planned", **WORK))).fetch("P1")

        assert_equal "unopened", facts[:state]
        assert_equal 6, facts[:risk]
        assert_equal "#{"a" * 77}…", facts[:plan]
        assert_equal TIME.iso8601(3), facts[:touched]
    end

    def test_a_goal_has_no_risk_and_no_plan
        facts = FACTS.of(tree_with(piece("P1"))).fetch("G1")

        assert_equal %i[state title touched], facts.keys.sort
    end

    def test_every_node_has_its_state_word_and_they_tell_states_apart
        tree = tree_of(pieces: [piece("P1", "verified"), piece("P2")])
        states = FACTS.of(tree).transform_values { it[:state] }

        assert_equal tree.nodes.to_h { [it.id, it.word] }, states
        refute_equal states.fetch("P1"), states.fetch("P2")
    end

    def test_the_index_rows_carry_the_tip_data_inert
        @journal.transaction { world }
        html = page

        assert_match(/<span class="code is-\w+" data-code="O1" data-state=/,
                     html)
        assert_match(/data-code="O1" data-state="waiting" data-title="[^"]+"/,
                     html)
    end

    private

    def tree_with(row)
        facts = LedgerViewer::Render::ThreadsTree::Facts
                .new(noticed: [], times: { "P1" => [TIME, TIME],
                                           "G1" => [TIME, TIME] }, here: nil)
        Tree.new(reading(pieces: [row]), facts)
    end

    def data_of(html)
        html.scan(/ (data-[a-z]+)="([^"]*)"/).to_h
    end
end

# The pages that have no pane: a closed ledger's page and the links page
# draw their codes inert or as links to the ledger's page, with the tip's
# data, and load the script that draws the tip (read through the asset
# it links, `assembled`).
class CodeTipClosedTest < ViewerTest
    include ClosedLedgers

    SCRIPT = "window.ItemCode = {"

    def test_a_closed_ledgers_page_loads_the_tip_and_its_codes_carry_the_data
        html = closed("/closed/#{gamma}")

        assert_includes assembled(html), SCRIPT
        assert_match(/<span class="code is-\w+" data-code="P1" data-state=/,
                     html)
    end

    def test_a_closed_ledgers_links_page_carries_the_data_too
        html = closed("/closed/#{gamma}/why/P1")

        assert_includes assembled(html), SCRIPT
        link = %(<a class="code[^"]*" href="[^"]*" data-code="P1" )
        assert_match(/#{link}aria-label="P1[^"]*" data-state=/, html)
    end
end
