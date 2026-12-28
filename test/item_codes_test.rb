# frozen_string_literal: true

require "test_helper"
require_relative "support/pane_page"

# An item's code is one thing on every page: Render::ItemCode in the
# server's pages, window.ItemCode (public/item_code.js) in the browser,
# and no other markup draws one. An interactive code is a link that the
# page selects in place, coloured by the item's state; inside a link of
# its own, or on a page with no pane, it is an inert span; a record's
# code reveals its record.
class ItemCodesTest < ViewerTest
    include PanePage

    CODES = LedgerViewer::Render::ItemCode
    SOURCES = %w[lib views public].freeze
    # What drew a code before ItemCode did.
    OLD = /thr-code|thr-scode|thr-id\b|thr-bcode|thr-pcode|is-split|
           id-link|thr-card|thr-tip|plainId/x

    def files
        SOURCES.flat_map { Dir[File.join(__dir__, "..", it, "**", "*")] }
               .select { File.file?(it) }
               .reject { it.include?("/vendor/") || it.end_with?(".json") }
    end

    def test_no_file_draws_a_code_the_old_way
        found = files.select { File.read(it, encoding: "UTF-8").match?(OLD) }

        assert_empty(found.map { File.basename(it) })
    end

    def test_no_server_renderer_writes_the_halves_of_a_code_itself
        halves = /class="l">/
        found = files.grep(%r{/(lib|views)/}).select do |file|
            File.read(file, encoding: "UTF-8").match?(halves)
        end

        assert_equal(%w[item_code.rb], found.map { File.basename(it) })
    end

    def test_a_code_is_two_halves_in_a_link_to_its_item
        html = CODES.html("P12", state: "live", title: "the title")

        assert_equal(<<~HTML.tr("\n", ""), html)
            <a class="code is-live" href="#outline/P12" data-code="P12"
             aria-label="P12, the title" data-state="live"
             data-title="the title"><span class="l">P</span><span
             class="n">12</span></a>
        HTML
    end

    def test_a_code_of_another_ledger_links_to_its_page
        html = CODES.html("P12", lid: "0123456789", view: "board")

        assert_includes html, %(href="/l/0123456789#board/P12")
        assert_includes html, %(data-lid="0123456789")
    end

    def test_a_record_code_links_to_its_record
        %w[X1 F2 C3 N4 D5].each do |id|
            assert_includes CODES.html(id), %(href="#record/#{id}")
        end
        assert_includes CODES.html("P1"), %(href="#outline/P1")
    end

    def test_an_inert_code_is_a_span_with_no_target
        html = CODES.html("O3", state: "waiting", inert: true)

        assert_equal %(<span class="code is-waiting"><span class="l">O</span>) +
                     %(<span class="n">3</span></span>), html
    end

    def test_a_state_that_is_none_of_the_six_colours_nothing
        refute_includes CODES.html("P1", state: "bogus"), "is-bogus"
        refute_includes CODES.html("P1", state: "bogus"), "data-state"
    end

    def test_the_title_is_escaped
        html = CODES.html("P1", title: %(a "b" <i>))

        assert_includes html, %(aria-label="P1, a &quot;b&quot; &lt;i&gt;")
        refute_includes html, "<i>"
    end

    def test_text_that_is_no_code_comes_back_escaped
        assert_equal "&lt;b&gt;", CODES.html("<b>")
    end

    def test_a_scope_with_no_pane_draws_inert_codes
        views = LedgerViewer::Render::Views.new(File.join(__dir__, "../views"))
        states = { "P1" => "done" }
        scope = LedgerViewer::Render::Scope.new(views, inert: true, states:)

        assert_includes scope.code("P1"), %(<span class="code is-done">)
        assert_includes scope.inline("see P1"), "see P1"
    end

    def test_a_pane_names_its_item_in_an_inert_code_and_links_to_its_why
        html = pane("P14")

        assert_includes html, %(<span class="code is-)
        assert_includes html, <<~HTML.tr("\n", "")
            <a class="thr-why" href="/l/#{@lid}/why/P14"
             aria-label="Why P14, and what it led to">Why</a>
        HTML
        refute_includes pane("O1"), "thr-why"
    end

    def test_a_code_in_a_pane_is_a_link_coloured_by_its_state
        html = pane("P14")

        assert_match(%r{<a class="code is-\w+" href="#outline/P13" }, html)
        assert_includes html, %(data-code="P13")
        assert_includes html, %(data-state=)
    end

    def test_a_code_of_a_known_item_in_the_words_of_a_pane_is_a_link
        html = pane("P15")

        assert_match(%r{<a class="code[^"]*" href="#outline/P14"}, html)
    end

    def test_a_code_the_ledger_does_not_know_stays_as_written
        text = LedgerViewer::Render::PaneText.new(
            LedgerViewer::Render::Scope.new(nil)
        ).html("see P999 and Z9")

        assert_equal "see P999 and Z9", text
    end

    def test_a_decision_of_the_record_can_be_revealed_by_its_code
        https "/l/#{@lid}/record"

        assert_includes last_response.body, %(data-record="X1")
        assert_includes last_response.body, %(tabindex="-1")
    end

    def test_the_records_own_codes_are_inert
        https "/l/#{@lid}/record"

        assert_match(/<span class="code[^"]*"><span class="l">/,
                     last_response.body)
    end
end
