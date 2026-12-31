# frozen_string_literal: true

require_relative "text"

module LedgerViewer
    module Render
        # The marker an item row carries when it has something to look at:
        # one small glyph and a count for each kind of attachment, under one
        # accessible name ("2 pictures, a diff"). The kinds and their
        # counts are the export's `attachments` (a node's `attach`). A click
        # on it opens the item's pane on the fold that shows them: Pictures
        # for a picture, a page and a figure, the change for a diff.
        # public/attachments.js draws the same marker for the rows the
        # scripts draw, from the same glyphs (test/attachments_test.rb keeps
        # the two alike).
        module Attachments
            # One kind: its words for one and for several, the pane's fold,
            # what the legend says and the glyph's strokes in a 12 by 12 box.
            Kind = Data.define(:one, :many, :fold, :meaning, :path)
            KINDS = {
                "picture" => Kind.new(
                    "a picture", "pictures", "pics",
                    "an image or a screenshot",
                    "M1.5 2.5h9v7h-9z M1.5 9l3-3 2 2 1.5-1.5 2.5 2.5 M8 4.5h.01"
                ),
                "page" => Kind.new(
                    "a page", "pages", "pics", "a mockup page",
                    "M1.5 2h9v8h-9z M1.5 4.5h9 M3 3.25h.01 M4.5 3.25h.01"
                ),
                "figure" => Kind.new(
                    "a figure", "figures", "pics", "a text figure",
                    "M1.5 1.5h9v9h-9z M3.5 4h5 M3.5 6h3.5 M3.5 8h4.5"
                ),
                "diff" => Kind.new(
                    "a diff", "diffs", "diff", "a piece's diff",
                    "M2.5 3.5h4 M4.5 1.5v4 M5.5 8.5h4 M2 10.5l8-9"
                )
            }.freeze

            module_function

            # COUNTS ({"picture" => 2, "diff" => 1}) in words: "2 pictures,
            # a diff"; "" for none.
            def name(counts)
                present(counts).map do |kind, count|
                    spec = KINDS.fetch(kind)
                    count == 1 ? spec.one : "#{count} #{spec.many}"
                end.join(", ")
            end

            # The marker of item ID, as markup; "" when COUNTS holds none.
            # `lid` names the ledger on a page that holds several (the
            # index), where a click must say which one.
            def marker(counts, id, lid: nil)
                words = Text.escape(name(counts))
                return "" if words.empty?

                kinds = present(counts).map { glyph(*it) }.join
                "<button type=\"button\" class=\"thr-att\" " \
                    "data-att=\"#{Text.escape(id)}\"#{lid_attr(lid)} " \
                    "data-att-fold=\"#{first_fold(counts)}\" " \
                    "aria-label=\"#{words}\" title=\"#{words}\">" \
                    "#{kinds}</button>"
            end

            # [[kind, glyph, what it says]] for the legend.
            def legend
                KINDS.map { |kind, spec| [kind, svg(kind), spec.meaning] }
            end

            def svg(kind)
                "<svg class=\"thr-att-g\" viewBox=\"0 0 12 12\" width=\"14\" " \
                    "height=\"14\" aria-hidden=\"true\" focusable=\"false\">" \
                    "<path d=\"#{KINDS.fetch(kind).path}\"/></svg>"
            end

            # The kinds of COUNTS held (a count above zero), in the order of
            # KINDS.
            def present(counts)
                KINDS.keys.filter_map do |kind|
                    [kind, counts[kind]] if counts[kind].to_i.positive?
                end
            end

            def glyph(kind, count)
                "<span class=\"k\" " \
                    "data-att-fold=\"#{KINDS.fetch(kind).fold}\" " \
                    "aria-hidden=\"true\">#{svg(kind)}#{count}</span>"
            end

            def first_fold(counts)
                KINDS.fetch(present(counts).first.first).fold
            end

            def lid_attr(lid) = lid ? %( data-att-lid="#{lid}") : ""
        end
    end
end
