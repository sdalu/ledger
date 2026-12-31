# frozen_string_literal: true

require "test_helper"
require_relative "support/threads_page"

# The item-code letters are drawn once, from Helpers::LEGEND_IDS, in the
# help legend of the ledger's page and in the index's.
class LegendLettersTest < ViewerTest
    include ThreadsPageSupport

    LEGEND_IDS = LedgerViewer::Render::Helpers::LEGEND_IDS

    def assert_every_letter(legend)
        LEGEND_IDS.each do |letter, meaning|
            said = Regexp.escape(CGI.escapeHTML(meaning))
            term = %r{<dt>[^\n]*>#{letter}</span>[^\n]*</dt>\s*<dd>#{said}</dd>}

            assert_match term, legend, "#{letter} with its meaning"
        end
    end

    def test_the_ledger_pages_legend_names_every_item_code
        legend = page[%r{<dl class="thr-defs-list">.*?</dl>}m]

        assert_includes legend, "Item codes"
        assert_operator legend.index("Item codes"), :<,
                        legend.index(">unopened<")
        assert_every_letter(legend)
    end

    def test_the_indexs_legend_names_every_item_code
        sign_in
        https "/"
        body = last_response.body
        legend = body[%r{<section class="ix-legend".*?</section>}m]

        assert_includes legend, "<h3>Item codes</h3>"
        assert_operator legend.index("Item codes"), :<,
                        legend.index("Attachments")
        assert_every_letter(legend)
    end
end
