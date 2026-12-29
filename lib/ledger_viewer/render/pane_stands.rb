# frozen_string_literal: true

require_relative "pane_raid"
require_relative "running"
require_relative "text"

module LedgerViewer
    module Render
        # "Where it stands" in an item's pane: its parent, what is inside
        # it, its next step, its return point and the path of return
        # points it leads to, its trigger, and the facts its own row adds
        # (a piece's route, delegate and commits, its RAID line and its
        # ties).
        class PaneStands
            INSIDE = 5
            # How far a path of return points is followed.
            DEPTH = 8
            THREADS = %i[piece question noticed].freeze

            # `reading`: the ledger's Reading, which its RAID line reads.
            def initialize(views, scope, tree, text, reading)
                @views = views
                @scope = scope
                @tree = tree
                @text = text
                @reading = reading
            end

            # The part for `node`, whose own row is `row`.
            def html(node, row)
                @row = row
                @views.render("ledger/pane_stands", @scope, locals(node),
                              verbatim: true)
            end

            private

            def locals(node)
                { thread: THREADS.include?(node.kind), facts: facts(node),
                  raid_help: PaneRaid.help,
                  next_step: node.next_step, path: path(node),
                  return_point: point(node.return_point),
                  trigger: @tree.trigger_of(node.id), **around(node) }
            end

            # The parent and what is inside, as links.
            def around(node)
                kids = @tree.children(node)
                parent = @tree.parent(node)
                { parent: parent && link(parent), parented: node.parented,
                  inside: kids.first(INSIDE).map { link(it) },
                  more: [kids.length - INSIDE, 0].max }
            end

            def link(node)
                title = Text.escape(Text.shorten(node.title, 46))
                "#{@text.link(node.id)} #{title}"
            end

            # A return point: an item as a link, else the words the ledger
            # holds, their codes links.
            def point(id) = id && (@tree[id] ? link(@tree[id]) : @text.html(id))

            # The return points of the return points, each a link.
            def path(node)
                out = []
                at = node
                while (id = at.return_point) && @tree[id] &&
                      out.length < DEPTH && !out.include?(id)
                    out << id
                    at = @tree[id]
                end
                return "" if out.empty?

                [node.id, *out].map { @text.link(it) }.join(" &rarr; ")
            end

            def facts(node)
                route = @row["route_text"].to_s
                commits = Array(@row["commits"])
                [(["Route", Text.escape(route)] unless route.empty?),
                 (["Delegate", delegate] if delegate),
                 (["Commits", codes(commits)] unless commits.empty?),
                 *raid(node)].compact
            end

            # The RAID line and the ties: a line each, as the cards drew them.
            def raid(node)
                PaneRaid.new(@scope.page, @reading).facts(node.kind, @row)
            end

            # What the hooks saw of the delegate of a piece out: at work
            # and its last call, or quiet and for how long.
            def delegate
                label = Running.delegate(@row)&.last
                label && Text.escape(label.delete_prefix("Delegate "))
            end

            def codes(list)
                list.map { "<code>#{Text.escape(it)}</code>" }.join(" ")
            end
        end
    end
end
