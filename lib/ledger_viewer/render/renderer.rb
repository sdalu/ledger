# frozen_string_literal: true

require_relative "../links_graph"
require_relative "age"
require_relative "closed_list"
require_relative "closed_page"
require_relative "helpers"
require_relative "index"
require_relative "notices"
require_relative "ledger_page"
require_relative "page"
require_relative "rail_nodes"
require_relative "reading"
require_relative "stamp"
require_relative "state_words"
require_relative "threads_page"
require_relative "threads_pane"
require_relative "threads_shell"
require_relative "threads_tree"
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
                @dir = File.dirname(config.stylesheet)
                @index = Index.new(views, scope, page, @dir)
                @ledger = LedgerPage.new(scope, page, ledgers, config)
                @page = page
                @ledgers = ledgers
                @views = views
                @scope = scope
            end

            # The page of the live ledger `entry` (Ledgers::Entry): the
            # tree in six views, the band, the pane, the record. Its
            # forms and its use are noted with the form token `token`; its
            # stamp is that ledger's alone, which /stamp and /events answer
            # for its lid.
            def threads(entry, token)
                reading = Reading.new(@ledgers.read(entry))
                rail = @index.rail(rail_nodes.of(@ledgers.all), entry.id)
                shell = ThreadsShell.new(
                    stamp: Stamp.of([entry]), token:, rail:,
                    waker_on: @ledgers.waker(entry).on
                )
                threads_page.html(entry, reading, @ledgers.threads_facts(entry),
                                  shell)
            end

            # The Record tab of the ledger `entry`, a fragment: its own
            # controls and its record.
            def record(entry, token)
                facts = @ledgers.threads_facts(entry)
                data = @ledgers.read(entry)
                tree = ThreadsTree.new(Reading.new(data), facts)
                Age.mark(@ledger.record(entry, data, token, facts.noticed,
                                        StateWords.of(tree)))
            end

            # The pane of item `id` of the ledger `entry`, a fragment, or
            # nil when the ledger has no such item.
            def pane(entry, id, token)
                reading = Reading.new(@ledgers.read(entry))
                tree = ThreadsTree.new(reading, @ledgers.threads_facts(entry))
                mockups = @ledger.mockups(@scope.page({}), entry, reading)
                ids = { lid: entry.id, token:, mockups: }
                ThreadsPane.new(@views, @scope, reading, tree, ids).html(id)
            end

            # The index page: every live ledger, read as the ledger page
            # reads it; `token` is the form token its pane's forms and its
            # seen marks carry.
            def index(token)
                entries = @ledgers.all
                sources = entries.map { source(it) }
                @index.html(sources, Stamp.of(entries), token)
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
                           styles: [public_file("links.css")],
                           scripts: [public_file("item_code.js")],
                           **look)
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

            # What the index reads of the live ledger `entry`.
            def source(entry)
                document = @ledgers.read(entry)
                Source.new(entry:, reading: Reading.new(document),
                           links: document.fetch("ledger"),
                           facts: @ledgers.threads_facts(entry),
                           moved: @ledgers.moved_since(entry))
            end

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

            def rail_nodes = @rail_nodes ||= RailNodes.new(@ledgers)

            def threads_page
                @threads_page ||= ThreadsPage.new(@views, @scope, @page, @dir)
            end

            # public/NAME, read once, beside the viewer's stylesheet.
            def public_file(name)
                (@public ||= {})[name] ||=
                    File.read(File.join(@dir, name), encoding: "UTF-8")
            end
        end
    end
end
