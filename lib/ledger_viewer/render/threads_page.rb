# frozen_string_literal: true

require "json"

require_relative "clock"
require_relative "helpers"
require_relative "reading"
require_relative "thread_state"
require_relative "threads_band"
require_relative "threads_shell"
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
                            "pieces done, dropped or kept and the " \
                            "noticed lines, in the states' words; " \
                            "the ledger's own controls first."
            }.freeze
            TABS = VIEWS.each_with_index.map do |(name, label), at|
                Tab.new(name, label, at + 1, WHY.fetch(name))
            end.freeze

            # The states, as the legend says them, in the order drawn, each
            # with what it means (ThreadState::MEANING).
            LEGEND = ThreadsTree::STATES.to_h do |state|
                [state, ThreadState::MEANING.fetch(state)]
            end.freeze

            # What the marks beside a state say, the legend's second list.
            MARKS = { "you are here" => "the item the session wrote last",
                      "unread" => "an answer filed and not read",
                      "sent, not filed" =>
                          "sent from this page; a session files it",
                      "flagged" => "a thread rule or the tree raised it" }
                    .freeze

            # `dir` holds the styles and scripts of ThreadsShell.
            def initialize(views, scope, page, dir)
                @views = views
                @scope = scope
                @page = page
                @dir = dir
            end

            # The page of the ledger `entry`: its Reading and the Facts of
            # its journal, and what it is drawn with around them
            # (ThreadsShell).
            def html(entry, reading, facts, shell)
                tree = ThreadsTree.new(reading, facts)
                shown = locals(entry, tree, reading, shell).merge(shell.rail)
                body = @views.render("ledger/threads", @scope, shown,
                                     verbatim: true)
                @page.html(title: "Ledger #{shown[:name]}", body:,
                           stamp: shell.stamp, threads: true,
                           styles: ThreadsShell::STYLES.map { file(it) },
                           scripts: ThreadsShell::SCRIPTS.map { file(it) })
            end

            # The tree as the document the script reads: `nodes` in the
            # outline's order, `here` and `first` the ids the views centre
            # on. Nothing in it changes with the clock: a request that finds
            # the ledger as it was draws the same data.
            def self.document(tree, reading, stamp, waker_on)
                { nodes: tree.nodes.map { with_trigger(it, tree) },
                  here: tree.here&.id,
                  first: tree.default&.id,
                  asks: tree.answers.map(&:to_h),
                  rev: stamp, band: ThreadsBand.of(reading, waker_on) }
            end

            # The node, the trigger its thread holds (nil for none) and the
            # flags the ledger raises on it.
            def self.with_trigger(node, tree)
                node(node).merge(trigger: tree.trigger_of(node.id),
                                 flags: tree.flags_of(node.id),
                                 attach: tree.reading.attachments_of(node.id))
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

            def locals(entry, tree, reading, shell)
                doc = self.class.document(tree, reading, shell.stamp,
                                          shell.waker_on)
                name = Helpers.project_name(entry.project, entry.path)
                { lid: entry.id, name:, place: Clock.short(entry.path),
                  written: Written.html(reading.updated, reading.stale_since),
                  token: shell.token, tabs: TABS, legend: LEGEND, marks: MARKS,
                  kept: ThreadState::KEPT,
                  json: self.class.script_json(doc) }
            end

            # public/NAME, read once.
            def file(name)
                (@files ||= {})[name] ||=
                    File.read(File.join(@dir, name), encoding: "UTF-8")
            end
        end
    end
end
