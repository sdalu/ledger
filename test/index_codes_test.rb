# frozen_string_literal: true

require "json"

require "test_helper"
require_relative "support/index_fixture"

# Every item code the index draws is ItemCode's (the letter on its pale
# half, the number on the chip's own, coloured by the item's state), in
# its inert form inside a link, which is the one target: the queue,
# Resume, the tree's pins and goals, the band's "you were here" and what
# moved since.
class IndexCodesTest < ViewerTest
    include IndexFixture

    def setup
        super
        @journal.transaction { world }
        @html = page
    end

    def chip(letter, number)
        Regexp.new(%(<span class="code[^"]*"[^>]*><span class="l">#{letter}) +
                   %(</span><span class="n">#{number}</span></span>))
    end

    def test_a_queue_entry_carries_the_code
        group = @html[%r{<li class="q-group".*?</li>\n</ul>}m]

        assert_match(/<a class="q-link pk"[^>]*>#{chip("O", 1)}/, group)
    end

    def test_a_waiting_item_wears_the_waiting_colour
        group = @html[%r{<li class="q-group".*?</li>\n</ul>}m]

        assert_includes group, %(<span class="code is-waiting" data-code="O1")
    end

    def test_resume_is_drawn_from_the_facts_the_code_is_made_of
        model = JSON.parse(@html[%r{data-rail-data[^>]*>(.*?)</script>}m, 1])
        node = model["ledgers"].find { it["pin"] && it["pin"]["id"] == "P1" }

        assert_includes node["facts"]["P1"], "state"
        assert_includes node["facts"]["P1"], "title"
    end

    def test_the_band_names_where_you_were_with_the_code
        band = @html[%r{<header class="band.*?</header>}m]

        assert_match(/You were here: <a class="pk"[^>]*>.*?<span class="code/m,
                     band)
    end

    def test_the_goal_rows_carry_the_code
        assert_match chip("G", 1), row(@html, @thesis)
    end

    def test_no_code_of_a_row_is_a_link_of_its_own
        rows = @html.split('<aside id="thr-pane"').first

        refute_match(/<a class="code/, rows)
    end
end
