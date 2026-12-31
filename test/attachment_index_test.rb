# frozen_string_literal: true

require "json"

require "test_helper"
require_relative "support/index_fixture"

# The attachments marker on the index's rows: the queue's entries and
# the Resume rows carry it with the ledger it belongs to, so a click
# opens the right item of the right ledger; an entry with nothing to
# look at carries none; the legend names the glyphs.
class AttachmentIndexTest < ViewerTest
    include IndexFixture

    def setup
        super
        @journal.transaction { world }
        file = File.join(@dir, "plot.png")
        File.write(file, "png")
        ledger("mockup", @thesis, file, "--question", "O1")
        ledger("mockup", @figures, file, "--piece", "P1", "--before")
        ledger("piece", @figures, "P1", "--next", "draw it")
    end

    def queue_item(address, id)
        html = page[%r{<ul class="ix-queue".*</aside>}m]
        group = html.split('<li class="q-group"').find do |part|
            part.include?(%(href="/l/#{lid(address)}"))
        end
        group.split('<li class="q-item"').find do |part|
            part.include?(%(data-item="#{id}"))
        end
    end

    def test_a_queue_entry_with_a_picture_carries_the_marker_and_its_ledger
        item = queue_item(@thesis, "O1")

        assert_includes item, %(aria-label="a picture")
        assert_includes item, %(data-att="O1" data-att-lid="#{lid(@thesis)}")
    end

    def test_a_queue_entry_without_attachments_carries_none
        refute_includes queue_item(@figures, "O1"), "thr-att"
    end

    def test_the_resume_row_is_given_the_attachments_of_the_last_item
        model = JSON.parse(page[%r{data-rail-data[^>]*>(.*?)</script>}m, 1])
        node = model["ledgers"].find { it["lid"] == lid(@figures) }

        assert_equal({ "picture" => 1 }, node["pin"]["attach"])
    end

    def test_the_marker_sits_beside_the_link_not_inside_it
        item = queue_item(@thesis, "O1")

        assert_operator item.index("</a>"), :<, item.index("<button")
    end

    def test_the_legend_names_the_four_glyphs
        legend = page[%r{<section class="ix-legend".*?</section>}m]
        keys = legend.scan(%r{</svg> (\w+)</span>}).flatten

        assert_equal %w[picture page figure diff], keys
    end
end
