# frozen_string_literal: true

require "ledger/threads_events"

require_relative "form"
require_relative "refusal"

module LedgerViewer
    # The threads page of a live ledger, GET /l/ID/threads, and the one
    # thing it sends: POST /l/ID/threads/seen, which records that a view
    # or a card was opened as an outcome row of kind `threads`, mechanism
    # `page` (Ledger::ThreadsEvents). Nothing else is written, and no
    # item of a ledger ever is. A Sinatra extension registered on Web,
    # whose helpers it uses.
    module ThreadsPages
        # What a page may say it opened: a view's name, or a thread's id.
        VIEWS = %w[outline map focus board answers].freeze
        KINDS = %w[goal piece question noticed ask].freeze
        ITEM = /\A[GPOUZ][1-9]\d*\z/
        EVENTS = %w[view-opened card-opened].freeze
        MAX_BODY = 1024

        def self.registered(app)
            app.helpers Helpers
            page(app)
            seen(app)
        end

        def self.page(app)
            app.get(%r{/l/([0-9a-f]{10})/threads}) do |lid|
                entry = settings.ledgers.find(lid) or not_found
                page_headers
                settings.renderer.threads(entry, form_token)
            end
        end

        def self.seen(app)
            app.post(%r{/l/([0-9a-f]{10})/threads/seen}) do |lid|
                entry = settings.ledgers.find(lid) or not_found
                note(entry)
                status 204
            end
        end

        # What the routes use.
        module Helpers
            private

            # A page's report of its use, from this viewer's own page and
            # its session; refused when it names neither a known event
            # nor a view or a thread.
            def note(entry)
                own_origin!
                request.body.rewind
                form = Form.parse(request.body.read(MAX_BODY).to_s)
                unless Rack::Utils.secure_compare(form["token"], form_token!)
                    raise Refusal.new(403, "The page is from an earlier run.")
                end

                record(entry, *ThreadsPages.what(form))
            end

            def record(entry, event, ref, detail)
                ledgers = settings.ledgers
                written = Ledger::ThreadsEvents.record(
                    mechanism: "page", event:, ref:, detail:,
                    ledger_id: entry.ledger_id, path: ledgers.journal.path,
                    err: nil
                )
                raise Refusal.new(503, "Not recorded.") unless written
            end
        end

        # [event, ref, detail] of the report `form` makes, or a Refusal.
        def self.what(form)
            event = form["event"]
            unless EVENTS.include?(event)
                raise Refusal.new(422, "No such event: #{event}.")
            end

            return [event, nil, view(form["detail"])] if event == "view-opened"

            [event, item(form["ref"]), kind(form.get("detail"))]
        end

        def self.view(name)
            return name if VIEWS.include?(name)

            raise Refusal.new(422, "No such view: #{name}.")
        end

        def self.kind(name) = KINDS.include?(name) ? name : nil

        def self.item(id)
            return id if ITEM.match?(id)

            raise Refusal.new(422, "No such thread: #{id}.")
        end
    end
end
