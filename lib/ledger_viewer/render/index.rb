# frozen_string_literal: true

require_relative "helpers"
require_relative "index_lists"
require_relative "index_node"
require_relative "index_rows"
require_relative "index_say"
require_relative "index_summary"
require_relative "index_tree"
require_relative "index_view"
require_relative "rail"

module LedgerViewer
    module Render
        # The index page: the projects as a tree of ledgers, their live
        # goals under them, each row saying what it owes in six states;
        # the queue of what waits on the user, grouped by ledger; what
        # moved since each ledger was marked seen; the last item written
        # in each project (Resume), the pins, and the ledger page's pane
        # mounted beside them, in which an item opens.
        class Index
            STYLES = %w[threads.css threads_pane.css threads_moved.css index.css
                        shell.css].freeze
            SCRIPTS = %w[item_code.js index.js threads_pane.js shell.js].freeze
            NOT_MARKED = %(<span class="muted">Mark a ledger seen to count ) \
                         "what moved.</span>"
            NOBODY = %(<span class="muted">No session has written yet.) \
                     "</span>"

            # `dir` holds the scripts and styles the page shares with the
            # ledger page (threads.css, threads_pane.css, threads_pane.js)
            # and its own (index.css, index.js).
            def initialize(views, scope, page, dir)
                @views = views
                @scope = scope
                @page = page
                @dir = dir
            end

            # SOURCES: a Source for each live ledger; `stamp` the page's
            # (Stamp.of); `token` the form token of the session, which the
            # pane's forms and the seen marks carry.
            def html(sources, stamp, token, now: Time.now)
                nodes = sources.map { IndexNode.new(it).node }
                roots = IndexTree.build(nodes)
                view = IndexView.new(@views, @scope, now)
                summary = IndexSummary.new(nodes, roots)
                body = body(view, nodes, roots, summary, token)
                @page.html(title: title(summary), body:, stamp:, index: true,
                           styles: STYLES.map { file(it) },
                           scripts: SCRIPTS.map { file(it) })
            end

            # What the ledger page's rail says (Rail#page) of NODES, the
            # Node of each live ledger; CURRENT the lid of the page's ledger.
            def rail(nodes, current, now: Time.now)
                roots = IndexTree.build(nodes)
                view = IndexView.new(@views, @scope, now)
                summary = IndexSummary.new(nodes, roots)
                Rail.new(view).page(nodes, roots, summary, current)
            end

            private

            def title(summary)
                count = summary.waiting
                count.zero? ? "All ledgers" : "(#{count}) All ledgers"
            end

            def body(view, nodes, roots, summary, token)
                lists = IndexLists.new(view, nodes)
                shown = {
                    **band(view, summary), **page(summary, token),
                    resume: Rail.new(view).resume(summary),
                    tree: IndexRows.new(view).tree(roots),
                    rail_mini: Rail.new(view).minis(nodes, nil),
                    queue: lists.queue, since: lists.since,
                    theirs: lists.theirs, legend: view.part("legend")
                }
                @views.render("index/body", @scope, shown, verbatim: true)
            end

            def page(summary, token)
                { token:, summary: line(summary), waits: summary.waiting }
            end

            # The line under the title: what the page counts.
            def line(summary)
                held = summary.held
                said = ["#{summary.waiting} waiting on you"]
                said << "#{held} held, not yours yet" if held.positive?
                said.join(" · ")
            end

            # The band: what moved, where the session last wrote, what
            # waits; each says it in a sentence, the glyphs as the rows.
            def band(view, summary)
                { moved: moved(summary), here: here(view, summary),
                  waiting: waiting(view, summary) }
            end

            def moved(summary)
                for_you, other = summary.moved
                if for_you.zero? && other.zero? && summary.unmarked.any?
                    return NOT_MARKED
                end

                total = for_you + other
                %(<a href="#since"><span class="st is-new">#{total} ) \
                    "moved since you looked</span></a> · #{for_you} for you"
            end

            def here(view, summary)
                found = summary.here
                return NOBODY unless found

                node = found.node
                id = found.pin[:id]
                link = view.link(node.lid, id)
                %(◎ You were here: <a class="pk" #{link}>) +
                    "#{Text.escape(node.name)} › " \
                    "#{@scope.code(id, state: node.states[id], inert: true)} " \
                    "#{Text.escape(found.pin[:title])}</a>"
            end

            def waiting(view, summary)
                count = summary.ledgers_waiting
                oldest = IndexSay.ago(summary.oldest, view.now, " · oldest ")
                %(<a href="#queue"><span class="st is-waiting">◆ ) \
                    "#{summary.waiting} waiting on you</span></a> in " \
                    "#{count} ledger#{Helpers.plural(count)}" \
                    "#{Text.escape(oldest)}"
            end

            # public/NAME, read once.
            def file(name)
                (@files ||= {})[name] ||=
                    File.read(File.join(@dir, name), encoding: "UTF-8")
            end
        end
    end
end
