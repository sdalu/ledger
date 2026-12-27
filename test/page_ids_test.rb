# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"

# What a screen reader needs from the markup: an id used once on a page
# so a label names its own control, and a link whose name says where it
# leads.
class PageIdsTest < ViewerTest
    include LedgerFixture

    ROUTE = ["--route", "sonnet, effort: low"].freeze

    def page_ids
        https "/l/#{@lid}/cards"
        last_response.body.scan(/\sid="([^"]+)"/).flatten
    end

    def test_no_id_repeats_on_a_page_with_a_question_and_a_piece
        ledger("piece", "new", *ROUTE, "--title", "write the lexer")
        sign_in

        assert_empty page_ids.tally.select { |_, n| n > 1 }.keys
    end

    def test_the_picture_label_names_the_textarea
        sign_in
        page_ids

        assert_includes last_response.body, %(for="picture-q-O1-text")
        assert_includes last_response.body, %(<textarea id="picture-q-O1-text")
    end

    def test_the_index_entry_link_names_the_item_and_its_ledger_group
        sign_in
        https "/"
        group = last_response.body[%r{<li class="q-group".*?</li>\n</ul>}m]

        link = %r{<a class="q-link pk" href="/l/\h+#outline/O1"[^>]*>}
        code = '<span class="thr-id"><span class="l">O</span>' \
               '<span class="n">1</span></span>'
        assert_match(/#{link}#{Regexp.escape(code)}/, group)
        assert_match(%r{<a class="q-name" href="/l/\h+">\w+</a>}, group)
    end
end
