# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"

# The pictures fold of an item's pane (GET /l/ID/pane/ITEM): the cards'
# own tiles (Mockups), open, so a thumbnail opens the lightbox, a
# before/after is one tile, an option's picture sits under it, and a
# pruned one is flagged.
class ThreadsPanePicturesTest < ViewerTest
    include LedgerFixture

    PIECE = ["new", "--title", "Fix the reorder", "--route",
             "sonnet, effort: low", "--status", "verified",
             "--verified-by", "me", "--evidence", "suite green",
             "--problem", "the fix is not committed",
             "--risk", "2/10 — the fix waits"].freeze

    def put(name, body)
        file = File.join(@dir, name)
        File.write(file, body)
        file
    end

    def pane(id)
        sign_in
        https "/l/#{@lid}/pane/#{id}"
        last_response.body
    end

    def fold(html) = html[%r{<details[^>]*data-key="pics".*?</details>}m]

    def pair_piece
        ledger("piece", *PIECE)
        ledger("mockup", put("before.svg", "<svg/>"), "--piece", "P1",
               "--before")
        ledger("mockup", put("after.svg", "<svg/>"), "--piece", "P1",
               "--after")
    end

    def test_a_piece_pane_draws_its_before_after_as_one_open_tile
        pair_piece
        html = fold(pane("P1"))

        assert_includes html, " open>"
        assert_includes html, %(<figure class="mock-tile is-pair">)
        assert_equal %w[Before After],
                     html.scan(%r{<span class="side-name">(\w+)</span>})
                         .flatten
        assert_equal 2, html.scan(%(<button type="button" class="a-expand"))
                            .size
        assert_includes html, "Pictures (2)"
    end

    def test_a_question_pane_draws_its_thumbnail_and_its_option_pictures
        ledger("mockup", put("page.svg", "<svg/>"), "--question", "O1")
        ledger("mockup", put("opt.svg", "<svg/>"), "--question", "O1",
               "--choice", "A")
        html = pane("O1")

        assert_includes fold(html), %(<figure class="mock-tile">)
        assert_includes fold(html), %(class="a-expand")
        form = html[%r{<form .*?data-form="answer".*?</form>}m]
        assert_equal 1, form.scan("thr-shot").size
        assert_includes form, "opt.svg"
    end

    # O1 naming pic.svg after its mockup was undone, pruned and restored.
    def prune_picture
        ledger("mockup", put("pic.svg", "<svg/>"), "--question", "O1")
        mark = @journal.db[:events].max(:id)
        ledger("undo")
        @journal.db[:events].update(at: Ledger::Write.now - (30 * 86_400_000))
        LedgerCommands.run(@journal, "prune-pictures", "--confirmed")
        ledger("restore", "--to", "E#{mark}")
    end

    def test_a_pruned_picture_is_flagged_not_dropped
        prune_picture

        assert_includes fold(pane("O1")), "mockup pic.svg: picture pruned"
    end

    def test_a_piece_without_pictures_has_no_fold
        ledger("piece", *PIECE)

        assert_nil fold(pane("P1"))
    end
end
