# frozen_string_literal: true

require "ledger/threads_events"

require_relative "form"
require_relative "refusal"

module LedgerViewer
    # What the ledger's page (GET /l/ID, drawn by Render::ThreadsPage)
    # asks beside itself: the pane of an item, GET /l/ID/pane/ITEM, and
    # the Record tab, GET /l/ID/record, both fragments; the old address
    # of the page, GET /l/ID/threads, which sends the browser to the
    # page (its fragment, the view, is kept by the browser); and the one
    # thing the page records of its use:
    # POST /l/ID/threads/seen, which notes that a view or a card was
    # opened, or a return point shown on a card, as an outcome row of kind
    # `threads` (Ledger::ThreadsEvents), mechanism `page`, or
    # `return-points` for a return point; and POST /l/ID/seen, which
    # marks the ledger seen, a `page.ledger-seen` row whose session is the
    # viewer's actor (Ledger::LedgerSeen). Nothing else is written, and
    # no item of a ledger ever is. A Sinatra extension registered on
    # Web, whose helpers it uses.
    module ThreadsPages
        # What a page may say it opened: a view's name, or a thread's id.
        VIEWS = %w[outline map focus board answers record].freeze
        KINDS = %w[goal piece question noticed ask].freeze
        ITEM = /\A[GPOUZ][1-9]\d*\z/
        # What the page may report: [mechanism, event].
        EVENTS = { "view-opened" => %w[page view-opened],
                   "card-opened" => %w[page card-opened],
                   "return-point-shown" => %w[return-points shown] }.freeze
        MAX_BODY = 1024

        def self.registered(app)
            app.helpers Helpers
            page(app)
            fragments(app)
            seen(app)
            mark(app)
        end

        def self.page(app)
            app.get(%r{/l/([0-9a-f]{10})/threads}) do |lid|
                settings.ledgers.find(lid) or not_found
                redirect to("/l/#{lid}", false), 301
            end
        end

        # The Record tab and the pane, fragments of the page.
        def self.fragments(app)
            app.get(%r{/l/([0-9a-f]{10})/record}) do |lid|
                fragment(lid) do |entry|
                    settings.renderer.record(entry, form_token)
                end
            end
            app.get(%r{/l/([0-9a-f]{10})/pane/([GPOUZ][1-9]\d*)}) do |lid, id|
                fragment(lid) do |entry|
                    settings.renderer.pane(entry, id, form_token)
                end
            end
        end

        def self.seen(app)
            app.post(%r{/l/([0-9a-f]{10})/threads/seen}) do |lid|
                entry = settings.ledgers.find(lid) or not_found
                note(entry)
                status 204
            end
        end

        # The user's mark that the ledger has been seen: the token of the
        # page, nothing else in the body.
        def self.mark(app)
            app.post(%r{/l/([0-9a-f]{10})/seen}) do |lid|
                entry = settings.ledgers.find(lid) or not_found
                marked(entry)
                status 204
            end
        end

        # What the routes use.
        module Helpers
            private

            # What `draw` makes of the live ledger `lid`'s entry, as a page
            # fragment; not found for a ledger or an item the journal lacks.
            def fragment(lid)
                entry = settings.ledgers.find(lid) or not_found
                page_headers
                yield(entry) or not_found
            end

            # A page's report of its use, from this viewer's own page and
            # its session; refused when it names neither a known event
            # nor a view or a thread.
            def note(entry)
                record(entry, ThreadsPages.what(posted))
            end

            # The mark of ENTRY seen, by the actor of the request.
            def marked(entry)
                posted
                record(entry, %w[page ledger-seen], session: actor)
            end

            # The form the page posted, once its origin and token hold.
            def posted
                own_origin!
                request.body.rewind
                form = Form.parse(request.body.read(MAX_BODY).to_s)
                unless Rack::Utils.secure_compare(form["token"], form_token!)
                    raise Refusal.new(403, "The page is from an earlier run.")
                end

                form
            end

            # WHAT is [mechanism, event, ref, detail].
            def record(entry, what, **extra)
                mechanism, event, ref, detail = what
                ledgers = settings.ledgers
                written = Ledger::ThreadsEvents.record(
                    mechanism:, event:, ref:, detail:, **extra,
                    ledger_id: entry.ledger_id, path: ledgers.journal.path,
                    err: nil
                )
                raise Refusal.new(503, "Not recorded.") unless written
            end
        end

        # [mechanism, event, ref, detail] of the report `form` makes, or
        # a Refusal.
        def self.what(form)
            name = form["event"]
            mechanism, event = EVENTS.fetch(name) do
                raise Refusal.new(422, "No such event: #{name}.")
            end
            if name == "view-opened"
                return [mechanism, event, nil, view(form["detail"])]
            end

            [mechanism, event, item(form["ref"]), kind(form.get("detail"))]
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
