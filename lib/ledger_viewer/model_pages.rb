# frozen_string_literal: true

module LedgerViewer
    # What the pages' scripts follow a change by: GET /l/ID/model, the
    # JSON a ledger's page draws its views from (the one it embeds), and
    # GET /model, the index's (the node of each live ledger). Each is
    # named by its stamp, sent as its ETag: a request that holds it
    # (If-None-Match) is answered 304 with no body, and the model is
    # not read for it. A ledger that is closed or unknown is not found.
    # A Sinatra extension registered on Web.
    module ModelPages
        def self.registered(app)
            app.helpers Helpers
            app.get(%r{/l/([0-9a-f]{10})/model}) { |lid| ledger_model(lid) }
            app.get("/model") { index_model }
        end

        # What the routes use.
        module Helpers
            private

            def ledger_model(lid)
                entry = settings.ledgers.find(lid) or not_found
                renderer = settings.renderer
                model(renderer.threads_stamp(entry)) do
                    renderer.threads_model(entry)
                end
            end

            def index_model
                entries = settings.ledgers.all
                renderer = settings.renderer
                model(renderer.index_stamp(entries)) do
                    renderer.index_model(entries)
                end
            end

            # The model named by `stamp` (its ETag), JSON, which the block
            # makes: 304 and no body to a request that holds it.
            def model(stamp)
                content_type "application/json; charset=utf-8"
                headers Headers::MODEL
                etag stamp
                yield
            end
        end
    end
end
