# frozen_string_literal: true

require_relative "item_code_attrs"
require_relative "text"

module LedgerViewer
    module Render
        # The one producer of an item's code in the pages the server draws
        # (public/item_code.js draws the same markup in the browser): the
        # letter on its pale half, the number on the chip's own, coloured
        # by the item's state. An interactive code is a real link to the
        # item (`#VIEW/ID`, another ledger's `/l/LID#VIEW/ID`) that the
        # page's script selects in place; a record's code (X, F, C, N, D)
        # reveals its record; where the code sits inside a link already,
        # or the page has no pane, it is an inert span and the row, or
        # nothing, is the target. Both carry the same data attributes
        # (ItemCodeAttrs), from which public/item_code.js draws the one
        # tip.
        module ItemCode
            ID = /\A([A-Z])([0-9]+)\z/
            # The codes of what the Record holds, not of a thread.
            RECORD = /\A[XFCND][1-9]\d*\z/
            # A code as prose writes it.
            IN_TEXT = /\b([A-Z][1-9]\d*)\b/
            STATES = %w[unopened live waiting parked done dropped].freeze

            # What a code is drawn from: `state` colours it (a state of
            # ThreadsTree, or nil for none), `title` names it for a screen
            # reader and the tip, `lid` is the ledger it belongs to when
            # that is not the page's, `view` the ledger-page view a link
            # opens in, `href` a destination of its own, `attrs` more
            # attributes, already written, for the element (a tip's
            # anchor); the rest is what the tip says: `reason` why it
            # stands in its state, `next_step`, `touched` as an ISO 8601
            # time, `risk` a piece's rating (0 to 10) and `plan` the first
            # line of its plan.
            Look = Data.define(:state, :title, :lid, :view, :href, :attrs,
                               :reason, :next_step, :touched, :risk,
                               :plan) do
                def initialize(state: nil, title: nil, lid: nil,
                               view: "outline", href: nil, attrs: "",
                               reason: nil, next_step: nil, touched: nil,
                               risk: nil, plan: nil)
                    super
                end
            end

            module_function

            # The code of ID, a span with no target when `inert`, else a
            # link; `look` is what Look takes.
            def html(id, inert: false, **look)
                id = id.to_s
                found = ID.match(id)
                return Text.escape(id) unless found

                look = Look.new(**look)
                halves = halves(found)
                return span(look, ItemCodeAttrs.data(id, look), halves) if inert

                link(id, look, halves)
            end

            def span(look, data, halves)
                %(<span class="#{klass(look.state)}" #{data}#{look.attrs}>) +
                    "#{halves}</span>"
            end

            def link(id, look, halves)
                %(<a class="#{klass(look.state)}" ) +
                    %(href="#{target(id, look)}" ) +
                    "#{ItemCodeAttrs.data(id, look, named: true)}" \
                    "#{look.attrs}>#{halves}</a>"
            end

            def id?(text) = ID.match?(text.to_s)

            def record?(id) = RECORD.match?(id.to_s)

            def klass(state)
                state = state.to_s
                return "code" unless STATES.include?(state)

                "code is-#{state}"
            end

            def halves(found)
                %(<span class="l">#{found[1]}</span>) +
                    %(<span class="n">#{found[2]}</span>)
            end

            # Where the link goes: a record's on its own tab, a thread's
            # on the view, another ledger's on that ledger's page.
            def target(id, look)
                return Text.escape(look.href) if look.href

                at = record?(id) ? "record/#{id}" : "#{look.view}/#{id}"
                look.lid ? "/l/#{look.lid}##{at}" : "##{at}"
            end
        end
    end
end
