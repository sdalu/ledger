# frozen_string_literal: true

require_relative "../links_graph"
require_relative "code_facts"
require_relative "reading"
require_relative "why"

module LedgerViewer
    module Render
        # The body of the links page of a piece or decision: what led to it,
        # what it led to, each item's code saying what the ledger holds of
        # it.
        class LinksPage
            def initialize(views, scope, ledgers)
                @views = views
                @scope = scope
                @ledgers = ledgers
            end

            # The body of the page of item `id` of the ledger `entry`,
            # called `name`; raises LinksGraph::Error when the ledger has no
            # such item.
            def body(entry, id, name)
                data = @ledgers.read(entry)
                facts = CodeFacts.read(@ledgers, entry, data)
                @views.render("ledger/links", @scope.page({}, facts:),
                              locals(entry, id, data, name))
            end

            private

            # The page's parts: its view, the links of its ids to their
            # pages, the crumbs back to the ledger, and the way to the
            # start's own row on the ledger page.
            def locals(entry, id, data, name)
                lid = entry.id
                href = lambda do |to|
                    Why.path(lid, to) if Why::STARTABLE.match?(to)
                end
                { view: LinksGraph.call(data, id), href:,
                  crumbs: Why.crumbs(lid, name),
                  card: Why.card(lid, id, Reading.new(data).decision_ids) }
            end
        end
    end
end
