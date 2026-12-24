# frozen_string_literal: true

require_relative "../links_graph"
require_relative "closed_list"
require_relative "closed_page"
require_relative "helpers"
require_relative "index"
require_relative "notices"
require_relative "ledger_page"
require_relative "page"
require_relative "reading"
require_relative "stamp"
require_relative "threads_page"
require_relative "views"
require_relative "why"

module LedgerViewer
    module Render
        # The pages, built from a Config and the journal's Ledgers: what
        # a route calls. No Sinatra in it.
        class Renderer
            VIEWS = File.expand_path("../../../views", __dir__)

            def initialize(config, ledgers, views_dir: VIEWS)
                views = Views.new(views_dir)
                scope = Scope.new(views)
                page = Page.new(views, scope, config.stylesheet, config.script)
                @index = Index.new(views, scope, page)
                @ledger = LedgerPage.new(scope, page, ledgers, config)
                @page = page
                @ledgers = ledgers
                @views = views
                @scope = scope
                @dir = File.dirname(config.stylesheet)
            end

            # The page of the ledger `entry` (Ledgers::Entry), for the
            # form token `token`; its stamp is that ledger's alone, which
            # /stamp and /events answer for its lid.
            def ledger(entry, token)
                @ledger.html(entry, @ledgers.read(entry), Stamp.of([entry]),
                             token)
            end

            # The threads page of the ledger `entry`, for the form token
            # `token` its use is recorded with; its stamp is that
            # ledger's alone, as the ledger page's.
            def threads(entry, token)
                reading = Reading.new(@ledgers.read(entry))
                threads_page.html(entry, reading, @ledgers.threads_facts(entry),
                                  Stamp.of([entry]), token)
            end

            # The index page: every live ledger's document.
            def index
                entries = @ledgers.all
                readings = entries.to_h { [it.id, @ledgers.read(it)] }
                @index.html(entries, readings, Stamp.of(entries))
            end

            # The page listing the closed ledgers, newest first.
            def closed_index
                closed = @ledgers.closed
                readings = closed.to_h do |one|
                    [one.entry.id, @ledgers.read(one.entry)]
                end
                ClosedList.new(@scope, @page).html(closed, readings)
            end

            # The read-only page of the closed ledger `closed`
            # (Ledgers::Closed).
            def closed_ledger(closed, token)
                entry = closed.entry
                @ledger.read_only(closed).html(entry, @ledgers.read(entry), "",
                                               token)
            end

            # The links page of piece or decision `id` of the ledger
            # `entry`: what led to it, what it led to (LinksGraph). Raises
            # LinksGraph::Error when the ledger has no such item. A closed
            # ledger's (`closed`) is read-only like its page.
            def links(entry, id, closed: false)
                name = Helpers.project_name(entry.project, entry.path)
                locals = links_locals(entry, id, @ledgers.read(entry), name)
                body = @views.render("ledger/links", @scope, locals)
                look = if closed then { closed: true, stamp: "" }
                       else { links: true, stamp: Stamp.of(@ledgers.all) }
                       end
                @page.html(title: "Why #{id} — #{name}", body:,
                           styles: [links_css], **look)
            end

            # The page that says a send was refused, or was not taken
            # because its token was not this session's (`stale`: the
            # keywords of Notices.stale).
            def refusal(why, stale = nil)
                body = if stale
                           Notices.stale(**stale)
                       else
                           Notices.refused(why)
                       end
                title = stale ? "Not sent yet" : "Not sent"
                @page.notice(title:, body:)
            end

            private

            # The links page's parts: its view, the links of its ids to
            # their pages, the crumbs back to the ledger, and the way to
            # the start's own row on the ledger page.
            def links_locals(entry, id, data, name)
                lid = entry.id
                href = lambda do |to|
                    Why.path(lid, to) if Why::STARTABLE.match?(to)
                end
                { view: LinksGraph.call(data, id), href:,
                  crumbs: Why.crumbs(lid, name),
                  card: Why.card(lid, id, Reading.new(data).decision_ids) }
            end

            def threads_page
                @threads_page ||= ThreadsPage.new(@views, @scope, @page, @dir)
            end

            # public/links.css, beside the viewer's stylesheet.
            def links_css
                @links_css ||= File.read(File.join(@dir, "links.css"),
                                         encoding: "UTF-8")
            end
        end
    end
end
