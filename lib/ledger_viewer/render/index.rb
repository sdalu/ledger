# frozen_string_literal: true

require_relative "helpers"
require_relative "index_lists"
require_relative "index_model"
require_relative "index_node"
require_relative "index_rows"
require_relative "index_say"
require_relative "index_summary"
require_relative "index_tree"
require_relative "index_view"

module LedgerViewer
    module Render
        # The index page: the projects as a tree of ledgers, their live
        # goals under them, each row saying what it owes in six states;
        # the queue of what waits on the user, grouped by ledger; what
        # moved since each ledger was marked seen; the pins, and the
        # ledger page's pane mounted beside them, in which an item opens.
        # The rail's squares and Resume are drawn by public/rail.js from
        # the index's model, which the page embeds (IndexModel).
        class Index
            STYLES = %w[threads.css threads_pane.css threads_moved.css index.css
                        shell.css].freeze
            SCRIPTS = %w[item_code.js attachments.js rail.js index.js
                         threads_pane.js shell.js].freeze
            NOT_MARKED = %(<span class="muted">Mark a ledger seen to count ) \
                         "what moved.</span>"
            NOBODY = %(<span class="muted">No session has written yet.) \
                     "</span>"

            # STYLES and SCRIPTS name the files of public/ the page shares
            # with the ledger page (threads.css, threads_pane.css,
            # threads_pane.js) and its own (index.css, index.js).
            # CLOCK gives the Time its ages are told from.
            def initialize(views, scope, page, clock: -> { Time.now })
                @views = views
                @scope = scope
                @page = page
                @clock = clock
            end

            # NODES: the Node of each live ledger; `stamp` the page's
            # (Stamp.of); `token` the form token of the session, which the
            # pane's forms and the seen marks carry.
            def html(nodes, stamp, token, now: @clock.call)
                roots = IndexTree.build(nodes)
                view = IndexView.new(@views, @scope, now)
                summary = IndexSummary.new(nodes, roots)
                carried = { token:, rail_json: IndexModel.json(nodes, stamp) }
                body = body(view, nodes, roots, summary, carried)
                @page.html(title: title(summary), body:, stamp:, index: true,
                           styles: STYLES, scripts: SCRIPTS)
            end

            private

            def title(summary)
                count = summary.waiting
                count.zero? ? "All ledgers" : "(#{count}) All ledgers"
            end

            # CARRIED: what the page's script reads, the form `token` and the
            # JSON of the rail's model.
            def body(view, nodes, roots, summary, carried)
                lists = IndexLists.new(view, nodes)
                shown = {
                    **band(view, summary), **page(summary), **carried,
                    tree: IndexRows.new(view).tree(roots),
                    queue: lists.queue, since: lists.since,
                    theirs: lists.theirs, legend: view.part("legend")
                }
                @views.render("index/body", @scope, shown, verbatim: true)
            end

            def page(summary)
                { summary: line(summary), waits: summary.waiting }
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
                    "#{@scope.node_code(node, id)} " \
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
        end
    end
end
