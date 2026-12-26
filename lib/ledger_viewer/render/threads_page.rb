# frozen_string_literal: true

require "json"

require_relative "clock"
require_relative "helpers"
require_relative "reading"
require_relative "threads_band"
require_relative "threads_tree"
require_relative "written"

module LedgerViewer
    module Render
        # A live ledger's page, GET /l/ID: the ledger as a tree
        # (ThreadsTree) in six views behind one tab bar (the Record tab,
        # which the script fills from /l/ID/record, is the sixth), the
        # selection shared by all of them and kept in the URL's fragment
        # (`#focus/P3`). Above them the band (where the session is, what
        # waits on you, what is in flight), beside them the pane of the
        # selected item (public/threads_pane.js, filled from
        # /l/ID/pane/ITEM). The server draws the header, the tabs and the
        # data, a JSON document of the nodes and the band; the script
        # (public/threads.js, with the geometry of the map and the board
        # in public/threads_layout.js) draws the views from it and draws
        # them again when the data changes. A page that sends only
        # entries to the ledger's inbox, and writes the outcome rows of
        # its own use.
        class ThreadsPage
            # name: what the fragment and the tab say; key: the keyboard's;
            # why: what the view is for.
            Tab = Data.define(:name, :label, :key, :why)

            # [name, label], in tab order; the key is the place in the
            # list, from 1.
            VIEWS = [%w[outline Outline], %w[map Map], %w[focus Focus],
                     %w[board Board], %w[answers Answers],
                     %w[record Record]].freeze
            WHY = {
                "outline" => "The whole tree, indented: the path to the " \
                             "selected thread is underlined, the thread " \
                             "you are in carries a pin.",
                "map" => "The tree drawn left to right, one box per thread: " \
                         "its state in words, the path to the selected " \
                         "thread drawn heavier, the thread you are in " \
                         "carrying a pin. A minus or plus beside a " \
                         "thread folds what is under it.",
                "focus" => "Only where you are looking: the path from the " \
                           "root, the thread, what is inside it and what " \
                           "waits.",
                "board" => "Threads by state rather than by parent: a column " \
                           "for each state, a long one cut to four " \
                           "with the rest a click away.",
                "answers" => "What you asked, with the answers, for " \
                             "reading back: asks whose thread is done " \
                             "first, then the rest, oldest first. Opening " \
                             "an answer never marks it read; only the " \
                             "button does.",
                "record" => "What is on record: decisions, facts, " \
                            "constraints, the criteria marked, the " \
                            "pieces settled and the questions decided; " \
                            "the ledger's own controls first."
            }.freeze
            TABS = VIEWS.each_with_index.map do |(name, label), at|
                Tab.new(name, label, at + 1, WHY.fetch(name))
            end.freeze

            # The states, as the legend says them, in the order drawn.
            STATE_WORDS = ThreadsTree::STATES.to_h { [it, it.to_s] }.freeze

            # What a state says of an ask, the legend's tooltip: a live ask
            # is the session's turn, a waiting one an answer unread.
            STATE_HINTS = {
                live: "in progress; an ask asked and not answered is the " \
                      "session's turn",
                waiting: "waits on you; an ask waits only as an answer unread"
            }.freeze

            # `dir` holds threads.css, threads_layout.js, threads.js and
            # threads_pane.js.
            def initialize(views, scope, page, dir)
                @views = views
                @scope = scope
                @page = page
                @dir = dir
            end

            # The page of the ledger `entry`: its Reading and the Facts of
            # its journal, the `stamp` it is drawn with and the form
            # token its use is noted with.
            def html(entry, reading, facts, stamp, token)
                tree = ThreadsTree.new(reading, facts)
                shown = locals(entry, tree, token, reading, stamp)
                body = @views.render("ledger/threads", @scope, shown,
                                     verbatim: true)
                @page.html(title: "Ledger #{shown[:name]}", body:, stamp:,
                           threads: true,
                           styles: [file(".css"), file("_pane.css")],
                           scripts: [file("_layout.js"), file(".js"),
                                     file("_pane.js")])
            end

            # The tree as the document the script reads: `nodes` in the
            # outline's order, `here` and `first` the ids the views centre
            # on. Nothing in it changes with the clock: a request that finds
            # the ledger as it was draws the same data.
            def self.document(tree, reading, stamp)
                { nodes: tree.nodes.map { with_trigger(it, tree) },
                  here: tree.here&.id,
                  first: tree.default&.id,
                  asks: tree.answers.map(&:to_h),
                  rev: stamp, band: ThreadsBand.of(reading) }
            end

            # The node, the trigger its thread holds (nil for none) and the
            # flags the ledger raises on it.
            def self.with_trigger(node, tree)
                node(node).merge(trigger: tree.trigger_of(node.id),
                                 flags: tree.flags_of(node.id))
            end

            def self.node(node)
                { id: node.id, kind: node.kind, title: node.title,
                  state: node.state, parent: node.parent,
                  parented: node.parented, children: node.children,
                  next: node.next_step, ret: node.return_point,
                  reason: node.reason, inside: node.open_inside,
                  opened: ms(node.opened),
                  touched: ms(node.touched), unread: node.unread }
            end

            def self.ms(time) = time && (time.to_f * 1000).round

            # JSON for a script element: no `<` in it, so no `</script>`.
            def self.script_json(document)
                JSON.generate(document).gsub("<", "\\u003c")
            end

            private

            def locals(entry, tree, token, reading, stamp)
                doc = self.class.document(tree, reading, stamp)
                name = Helpers.project_name(entry.project, entry.path)
                { lid: entry.id, name:, place: Clock.short(entry.path),
                  written: Written.html(reading.updated, reading.stale_since),
                  token:, tabs: TABS, states: STATE_WORDS, hints: STATE_HINTS,
                  json: self.class.script_json(doc) }
            end

            # public/threadsTAIL, read once.
            def file(tail)
                (@files ||= {})[tail] ||=
                    File.read(File.join(@dir, "threads#{tail}"),
                              encoding: "UTF-8")
            end
        end
    end
end
