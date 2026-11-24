# frozen_string_literal: true

module LedgerViewer
    # The closed ledgers, read-only: GET /closed (the list), /closed/L<n>
    # (a ledger's page) and /closed/L<n>/why/P<n> or X<n> (its links
    # page). A closed ledger is named by its row id, L<n>; a live
    # ledger's, or one the journal lacks, is not found. No route here
    # writes. A Sinatra extension registered on Web, whose helpers it
    # uses.
    module ClosedPages
        def self.registered(app)
            list(app)
            page(app)
            links(app)
        end

        def self.list(app)
            app.get "/closed" do
                page_headers
                settings.renderer.closed_index
            end
        end

        def self.page(app)
            app.get(%r{/closed/(L[1-9]\d*)}) do |lid|
                closed = settings.ledgers.find_closed(lid) or not_found
                page_headers
                settings.renderer.closed_ledger(closed, form_token)
            end
        end

        def self.links(app)
            app.get(%r{/closed/(L[1-9]\d*)/why/([PX][1-9]\d*)}) do |lid, id|
                closed = settings.ledgers.find_closed(lid) or not_found
                page_headers
                settings.renderer.links(closed.entry, id, closed: true)
            rescue LinksGraph::Error
                not_found
            end
        end
    end
end
