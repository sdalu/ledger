# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"

# What a screen reader needs from the markup: an id used once on a page
# so a label names its own control, and a link whose name says where it
# leads.
class PageIdsTest < ViewerTest
    include LedgerFixture

    ROUTE = ["--route", "sonnet, effort: low"].freeze

    # The ids of the panes of every item, one fragment after the other.
    def page_ids(*items)
        items.flat_map do |id|
            https "/l/#{@lid}/pane/#{id}"
            last_response.body.scan(/\sid="([^"]+)"/).flatten
        end
    end

    def test_no_id_repeats_in_the_pane_of_a_question_or_a_piece
        ledger("piece", "new", *ROUTE, "--title", "write the lexer")
        sign_in

        %w[O1 P1].each do |id|
            assert_empty page_ids(id).tally.select { |_, n| n > 1 }.keys, id
        end
    end

    def test_the_picture_label_names_the_textarea
        sign_in
        page_ids("O1")

        assert_includes last_response.body, %(for="f-O1-picture-text")
        assert_includes last_response.body, %(<textarea id="f-O1-picture-text")
    end

    def test_the_index_entry_link_names_the_item_and_its_ledger_group
        sign_in
        https "/"
        group = last_response.body[%r{<li class="q-group".*?</li>\n</ul>}m]

        link = %r{<a class="q-link pk" href="/l/\h+#outline/O1"[^>]*>}
        head = %(<span class="code is-waiting" data-code="O1"[^>]*>)
        halves = %(<span class="l">O</span><span class="n">1</span></span>)
        assert_match(/#{link}#{head}#{halves}/, group)
        assert_match(%r{<a class="q-name" href="/l/\h+">\w+</a>}, group)
    end
end
