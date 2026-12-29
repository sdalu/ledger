# frozen_string_literal: true

require_relative "age"
require_relative "assets"
require_relative "closed_list"
require_relative "closed_page"
require_relative "code_facts"
require_relative "helpers"
require_relative "index"
require_relative "index_model"
require_relative "nodes"
require_relative "notices"
require_relative "ledger_page"
require_relative "links_page"
require_relative "page"
require_relative "reading"
require_relative "stamp"
require_relative "threads_page"
require_relative "threads_pane"
require_relative "threads_shell"
require_relative "threads_tree"
require_relative "views"

module LedgerViewer
    module Render
        # The pages, built from a Config and the journal's Ledgers: what
        # a route calls. No Sinatra in it.
        class Renderer
            VIEWS = File.expand_path("../../../views", __dir__)

            # The files of public/, under the URLs the pages link them by.
            attr_reader :assets

            # CLOCK gives the Time a page's ages are told from.
            def initialize(config, ledgers, views_dir: VIEWS,
                           clock: -> { Time.now })
                views = Views.new(views_dir)
                scope = Scope.new(views)
                @assets = Assets.new(config.public_dir, prefix: config.prefix)
                page = Page.new(views, scope, @assets)
                @index = Index.new(views, scope, page, clock:)
                @ledger = LedgerPage.new(scope, page, ledgers, config)
                @page = page
                @ledgers = ledgers
                @views = views
                @scope = scope
            end

            # The page of the live ledger `entry` (Ledgers::Entry), one of
            # `entries` (Ledgers#all, which the request read once): the
            # tree in six views, the band, the pane, the record. Its
            # forms and its use are noted with the form token `token`; its
            # stamp is that ledger's alone, which /stamp and /events answer
            # for its lid.
            def threads(entries, entry, token)
                reading = Reading.new(@ledgers.read(entry))
                rail = @index.rail(nodes.of(entries), entry.id)
                shell = ThreadsShell.new(stamp: Stamp.of([entry]), token:,
                                         rail:, model: threads_model(entry))
                threads_page.html(entry, reading, shell)
            end

            # The model of the live ledger `entry`, JSON: what its page
            # embeds and GET /l/ID/model answers, kept while the ledger
            # has its version (and the minute, and its waker's state).
            def threads_model(entry)
                waker = @ledgers.waker(entry).on
                @ledgers.derived.of(entry, :model, waker) do
                    ThreadsPage.model(Reading.new(@ledgers.read(entry)),
                                      @ledgers.threads_facts(entry),
                                      Stamp.of([entry]), waker)
                end
            end

            # The stamp that names `entry`'s model (its ETag), which is the
            # page's own.
            def threads_stamp(entry) = Stamp.of([entry])

            # The index's model, JSON (IndexModel): the node of each of
            # `entries` (Ledgers#all) and what moved in it since it was
            # marked seen.
            def index_model(entries)
                IndexModel.json(nodes.moved_of(entries), Stamp.of(entries))
            end

            # The stamp that names the index's model (its ETag).
            def index_stamp(entries) = Stamp.of(entries)

            # The Record tab of the ledger `entry`, a fragment: its own
            # controls and its record.
            def record(entry, token)
                facts = @ledgers.threads_facts(entry)
                data = @ledgers.read(entry)
                tree = ThreadsTree.new(Reading.new(data), facts)
                Age.mark(@ledger.record(entry, data, token, facts.noticed,
                                        CodeFacts.of(tree)))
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

            # The index page: `entries` (Ledgers#all, which the request read
            # once), each read as the ledger page reads it; `token` is the
            # form token its pane's forms and its seen marks carry.
            def index(entries, token)
                @index.html(nodes.moved_of(entries), Stamp.of(entries), token)
            end

            # The page listing the closed ledgers, newest first.
            def closed_index
                closed = @ledgers.closed
                summaries = closed.to_h { [it.entry.id, summary(it.entry)] }
                ClosedList.new(@scope, @page).html(closed, summaries)
            end

            # The read-only page of the closed ledger `closed`
            # (Ledgers::Closed).
            def closed_ledger(closed, token)
                entry = closed.entry
                scripts = %w[item_code.js]
                @ledger.read_only(closed).html(entry, @ledgers.read(entry), "",
                                               token, scripts:)
            end

            # The links page of piece or decision `id` of the ledger
            # `entry`: what led to it, what it led to (LinksGraph). Raises
            # LinksGraph::Error when the ledger has no such item. A closed
            # ledger's (`closed`) is read-only like its page; a live
            # one's page carries the stamp of `entries` (Ledgers#all).
            def links(entry, id, closed: false, entries: nil)
                name = Helpers.project_name(entry.project, entry.path)
                body = links_page.body(entry, id, name)
                look = if closed then { closed: true, stamp: "" }
                       else { links: true, stamp: Stamp.of(entries) }
                       end
                @page.html(title: "Why #{id} — #{name}", body:,
                           styles: %w[links.css], scripts: %w[item_code.js],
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

            def nodes = @nodes ||= Nodes.new(@ledgers)

            # What the closed list says of the ledger `entry`, kept like a
            # node.
            def summary(entry)
                @ledgers.derived.of(entry, :closed) do
                    reading = Reading.new(@ledgers.read(entry))
                    ClosedList.summary(entry, reading)
                end
            end

            def links_page
                @links_page ||= LinksPage.new(@views, @scope, @ledgers)
            end

            def threads_page
                @threads_page ||= ThreadsPage.new(@views, @scope, @page)
            end
        end
    end
end
