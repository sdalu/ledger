# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"

# A piece awaiting the user's word, under Waiting on you: its before and
# after drawn side by side, before left, or its reason for none.
class PiecePicturesTest < ViewerTest
    include LedgerFixture

    PIECE = ["new", "--title", "Fix the reorder", "--route",
             "sonnet, effort: low", "--status", "verified",
             "--verified-by", "me", "--evidence", "suite green",
             "--problem", "the fix is not committed",
             "--risk", "2/10 — the fix waits"].freeze

    def card
        sign_in
        https "/l/#{@lid}"
        last_response.body[%r{<li[^>]* id="p-P1".*?</li>}m]
    end

    def side(role, ext = "svg", body = "<svg/>")
        file = File.join(@dir, "#{role}.#{ext}")
        File.write(file, body)
        ledger("mockup", file, "--piece", "P1", "--#{role}")
    end

    # P1 with both sides placed, awaiting commit and push: its card.
    def paired_card
        ledger("piece", *PIECE)
        side("before")
        side("after")
        ledger("piece", "P1", "--awaits", "commit, push")
        card
    end

    def test_the_pair_is_drawn_before_left_after_right
        html = paired_card

        assert_includes html, %(<figure class="mock-tile is-pair">)
        assert_equal %w[Before After],
                     html.scan(%r{<span class="side-name">(\w+)</span>})
                         .flatten
        assert_operator html.index("/before.svg"), :<,
                        html.index("/after.svg")
        refute_includes html, "no picture:"
    end

    def test_a_reason_is_a_muted_line
        ledger("piece", *PIECE, "--awaits", "commit",
               "--no-picture", "a <wording> change")
        html = card

        assert_includes html, %(<p class="no-picture">no picture: a ) +
                              %(&lt;wording&gt; change</p>)
        refute_includes html, "mock-tile"
    end

    def test_a_redraw_is_a_muted_line_where_the_pair_sat
        ledger("piece", *PIECE)
        side("before")
        side("after")
        ledger("piece", "P1", "--awaits", "commit",
               "--picture-pending", "the <order> changed")
        html = card

        assert_includes html, %(<p class="no-picture">Picture being ) +
                              %(redrawn: the &lt;order&gt; changed</p>)
        refute_includes html, "mock-tile"
    end

    # P1 with a twenty-line text before and after, awaiting commit: the
    # markup of each of its sides.
    def text_sides
        ledger("piece", *PIECE)
        %w[before after].each do |role|
            side(role, "txt", (1..20).map { "#{role} line #{it}" }.join("\n"))
        end
        ledger("piece", "P1", "--awaits", "commit, push")
        card.scan(%r{<div class="side">.*?</div>}m)
    end

    def test_a_text_side_is_a_text_tile_holding_its_own_full_copy
        sides = text_sides

        assert_equal 2, sides.length
        sides.zip(%w[before after]) do |html, role|
            assert_equal 1, html.scan("figure-full").length
            assert_includes html, "#{role} line 20"
            refute_includes html, "iframe"
        end
    end

    def test_an_html_tile_has_an_expand_beside_its_link_out
        place("page.html" => "<p>hi</p>")
        sign_in
        https "/l/#{@lid}"
        tile = last_response.body[%r{<figure class="mock-tile">.*?</figure>}m]

        caption = tile[/<figcaption>.*/m]

        assert_match(/<button type="button" class="a-expand" data-src=/,
                     caption)
        assert_includes caption, 'data-kind="page"'
        assert_operator caption.index("Expand</button>"), :<,
                        caption.index("Open in a new tab")
    end

    def test_an_image_tile_has_no_caption_expand
        place("one.svg" => "<svg/>")
        sign_in
        https "/l/#{@lid}"
        tile = last_response.body[%r{<figure class="mock-tile">.*?</figure>}m]

        refute_includes tile[/<figcaption>.*/m], "a-expand"
    end
end
