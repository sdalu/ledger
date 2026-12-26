# frozen_string_literal: true

require_relative "age"
require_relative "index_say"
require_relative "text"

module LedgerViewer
    module Render
        # What the pieces of the index's page share: the views, the clock
        # its ages are said at, the partials of views/index/ and the
        # attributes of a link that opens an item in the pane.
        class IndexView
            attr_reader :now

            def initialize(views, scope, now)
                @views = views
                @scope = scope
                @now = now
            end

            # The partial NAME of views/index/ with its LOCALS, as markup.
            def part(name, **locals)
                @views.render("index/#{name}", @scope, locals, verbatim: true)
            end

            # The chips partial: OWN, SUB, COUNT as IndexSay.chips takes them.
            def chips(own, sub, count)
                part("chips", chips: IndexSay.chips(own, sub, count, now))
            end

            # An age said now, bracketed for the script.
            def age(time) = IndexSay.age(time, now)

            # The attributes of a link to the item ID of the ledger LID: its
            # address, and what the script opens it in the pane by.
            def link(lid, id, view = nil)
                href = IndexSay.href(lid, id, view)
                %(href="#{Text.escape(href)}" data-lid="#{lid}" ) +
                    %(data-item="#{Text.escape(id)}")
            end
        end
    end
end
