# frozen_string_literal: true

require "test_helper"
require_relative "support/index_fixture"

# Every item code the index draws is the ledger page's chip (the letter on
# its pale half, the number on the chip's own), in its non-interactive
# form inside a link: the queue, Resume, the tree's pins and goals, the
# band's "you were here" and what moved since.
class IndexCodesTest < ViewerTest
    include IndexFixture

    def setup
        super
        @journal.transaction { world }
        @html = page
    end

    def chip(letter, number)
        %(<span class="thr-id"><span class="l">#{letter}</span>) +
            %(<span class="n">#{number}</span></span>)
    end

    def test_the_helper_draws_the_two_halves
        assert_equal chip("P", 12), LedgerViewer::Render::Helpers.item_code("P12")
    end

    def test_a_queue_entry_carries_the_chip
        group = @html[%r{<li class="q-group".*?</li>\n</ul>}m]

        assert_match(/<a class="q-link pk"[^>]*>#{Regexp.escape(chip("O", 1))}/,
                     group)
    end

    def test_resume_carries_the_chip
        resume = @html[%r{<ul class="resume".*?</ul>}m]

        link = '<a class="res-item pk"[^>]*>'
        assert_match(/#{link}#{Regexp.escape(chip("P", 1))}/, resume)
    end

    def test_the_band_names_where_you_were_with_the_chip
        band = @html[%r{<header class="band.*?</header>}m]

        assert_match(/You were here: <a class="pk"[^>]*>.*?thr-id/m, band)
    end

    def test_the_goal_rows_carry_the_chip
        assert_includes row(@html, @thesis), chip("G", 1)
    end

    def test_no_row_draws_a_bare_code
        refute_includes @html, 'class="code"'
    end

    def test_a_chip_in_a_link_is_never_a_button
        refute_includes @html, 'class="thr-code"'
    end
end
