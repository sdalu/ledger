# frozen_string_literal: true

require_relative "attachments"
require_relative "index_say"
require_relative "index_tree"
require_relative "text"

module LedgerViewer
    module Render
        # The rail of the shell (public/shell.css), the strip beside the
        # views of the index and of a ledger's page: collapsed, one
        # square for each ledger with what it owes; open, the ledgers as
        # a tree with what each owes, the queue of what waits on the user
        # and Resume. Built from the nodes the index reads (IndexNode),
        # so both pages say the same figures.
        class Rail
            NOTHING = %(<p class="lede">Nothing waits on you.</p>)

            # IndexView, the partials and links of the index.
            def initialize(view)
                @view = view
            end

            # What the ledger page's rail says: the collapsed squares
            # (`rail_mini`) and the open rail (`rail_full`: the ledgers as
            # a tree, what waits, Resume); CURRENT is the page's ledger.
            def page(nodes, roots, summary, current)
                full = @view.part("rail_full", tree: tree(roots, current),
                                               queue: queue(nodes),
                                               resume: resume(summary))
                { rail_mini: minis(nodes, current), rail_full: full }
            end

            # The last item the session wrote in each project, one row each.
            def resume(summary)
                summary.resume.map do |found|
                    pin = found.pin
                    link = @view.link(found.node.lid, pin[:id])
                    @view.part("resume", name: found.name, id: pin[:id],
                                         title: pin[:title], link:,
                                         at: IndexSay.when(pin[:at], @view.now),
                                         marker: marker(found))
                end.join
            end

            # The collapsed rail's squares, the newest write first; the
            # one of CURRENT (a ledger's lid, or nil) marks the page.
            def minis(nodes, current)
                nodes.sort_by { -it.updated.to_f }.map do |node|
                    @view.part("rail_mini", node:, here: node.lid == current,
                                            short: short(node.name))
                end.join
            end

            # The ledgers as nested lists: a ledger under the one it serves,
            # the ledgers of one place under their family.
            def tree(roots, current)
                roots.map { entry(it, current) }.join
            end

            # What waits on the user, one group for each ledger, every entry
            # a link to its item; the ledger moved last first.
            def queue(nodes)
                groups = nodes.select { it.figures.waiting.positive? }
                              .sort_by { -it.waits.owed.first.moved.to_f }
                return NOTHING if groups.empty?

                items = groups.map { group(it) }.join
                %(<ul class="rail-queue">#{items}</ul>)
            end

            private

            def marker(found)
                Attachments.marker(found.pin[:attach], found.pin[:id],
                                   lid: found.node.lid)
            end

            # Two letters stand for a ledger in the collapsed rail.
            def short(name) = name.scan(/\p{Alnum}/).first(2).join.capitalize

            def entry(item, current)
                return family(item, current) if item.is_a?(Family)

                branch(item, current)
            end

            def family(item, current)
                inner = item.branches.map { branch(it, current) }.join
                %(<li><span class="rt-fam">#{Text.escape(item.name)}</span>) +
                    "<ul>#{inner}</ul></li>"
            end

            def branch(item, current)
                node = item.node
                subs = item.subs.map { branch(it, current) }.join
                subs = "<ul>#{subs}</ul>" unless subs.empty?
                @view.part("rail_node", node:, subs:,
                                        here: node.lid == current)
            end

            def group(node)
                entries = node.waits.owed
                links = entries.map { @view.link(node.lid, it.id, it.view) }
                markers = entries.map do |entry|
                    Attachments.marker(entry.attach, entry.id, lid: node.lid)
                end
                @view.part("rail_group", node:, entries:, links:, markers:)
            end
        end
    end
end
