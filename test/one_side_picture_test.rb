# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"

# A piece holding only one of its before and after, on record: the page
# draws that side under its word, with a text picture's full copy.
class OneSidePictureTest < ViewerTest
    include LedgerFixture

    PIECE = ["new", "--title", "Fix the reorder", "--route",
             "sonnet, effort: low", "--status", "verified",
             "--verified-by", "me", "--evidence", "suite green"].freeze

    # The record of a page whose P1 landed with its after only (a piece
    # awaiting a word needs both, so it is on record).
    def record
        ledger("piece", *PIECE)
        file = File.join(@dir, "after.txt")
        File.write(file, "after line 1\nafter line 2")
        ledger("mockup", file, "--piece", "P1", "--after")
        ledger("piece", "P1", "--commits", "abc1234")
        sign_in
        https "/l/#{@lid}/cards"
        last_response.body[/id="record".*/m].to_s
    end

    def test_the_side_is_drawn_under_its_word_with_its_full_copy
        html = record

        assert last_response.ok?
        assert_equal %w[After], html.scan(/side-name">(\w+)</).flatten
        assert_equal 1, html.scan('<pre class="figure-text figure-full"').size
        assert_includes html, "after line 2"
    end
end
