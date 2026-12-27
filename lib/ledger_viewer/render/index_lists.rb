# frozen_string_literal: true

require_relative "attachments"
require_relative "index_say"

module LedgerViewer
    module Render
        # The lists of the index drawn from its nodes: the queue of what
        # waits on the user, grouped by ledger (the ledger moved last
        # first, three entries each, the rest behind "+k more"), what
        # moved since the ledgers were marked seen, and what is the
        # sessions' turn, held apart from what is owed.
        class IndexLists
            SHOWN = 3
            KINDS = { for_you: ["is-waiting", "for you"],
                      moved: %w[is-none moved] }.freeze

            def initialize(view, nodes)
                @view = view
                @nodes = nodes
            end

            # The queue: one group for each ledger with something owed.
            def queue
                groups = @nodes.select { it.figures.waiting.positive? }
                               .sort_by { -it.waits.owed.first.moved.to_f }
                @view.part("queue", groups: drawn(groups),
                                    lede: lede(groups))
            end

            # What moved since each ledger's mark, one block for each
            # ledger that moved; the ledgers never marked apart.
            def since
                marked = @nodes.select { it.moved&.count&.positive? }
                lists = marked.sort_by { -it.moved.since.to_f }
                              .map { moved(it) }.join
                @view.part("since", lists:,
                                    unmarked: @nodes.select { it.moved.nil? })
            end

            # The sessions' turn: held questions, then what was sent and
            # not taken.
            def theirs
                rows = @nodes.flat_map { rows(it) }
                return "" if rows.empty?

                @view.part("theirs", rows:)
            end

            private

            # The groups as markup, each told the place in the queue of its
            # first entry.
            def drawn(groups)
                at = 0
                groups.map do |node|
                    group(node, at).tap { at += node.waits.owed.length }
                end.join
            end

            def lede(groups)
                total = groups.sum { it.figures.waiting }
                "#{total} in #{groups.length} " \
                    "ledger#{Helpers.plural(groups.length)}, grouped by " \
                    "ledger, the most recently moved first; #{SHOWN} each."
            end

            def group(node, position)
                entries = node.waits.owed
                oldest = IndexSay.ago(node.figures.oldest, @view.now,
                                      " · oldest ")
                @view.part("group", node:, entries:, shown: SHOWN,
                                    pos: position, oldest:,
                                    dormant: dormant(node),
                                    links: entries.map { link(node, it) },
                                    ages: entries.map { age(it) },
                                    markers: entries.map { marker(node, it) })
            end

            def link(node, entry) = @view.link(node.lid, entry.id, entry.view)

            def marker(node, entry)
                Attachments.marker(entry.attach, entry.id, lid: node.lid)
            end

            def age(entry)
                entry.since ? @view.age(entry.since) : "held"
            end

            def dormant(node)
                return unless IndexSay.dormant?(node.updated,
                                                node.figures.waiting,
                                                @view.now)

                @view.age(node.updated)
            end

            def moved(node)
                found = node.moved
                entries = [*entries(node, found.for_you, :for_you),
                           *entries(node, found.moved, :moved)]
                since = IndexSay.when(found.since, @view.now)
                @view.part("moved", node:, entries:, count: found.count,
                                    since:)
            end

            def entries(node, list, kind)
                css, label = KINDS.fetch(kind)
                list.map do |item|
                    { css:, label:, **item.slice(:code, :title, :change),
                      link: @view.link(node.lid, item[:code]),
                      at: @view.age(Time.at(item[:at] / 1000.0)) }
                end
            end

            def rows(node)
                [*node.waits.held, *node.waits.sent].map do |wait|
                    { title: wait.title, name: node.name, id: wait.id,
                      tag: wait.tag, link: @view.link(node.lid, wait.id) }
                end
            end
        end
    end
end
