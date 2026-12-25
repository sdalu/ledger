# frozen_string_literal: true

require "ledger/tree"

module Ledger
    module ThreadFlags
        # The flags of one ledger's own tree: unopened threads left
        # alone, a goal with many side goals, a thread left alone with
        # live threads under it. A side goal is a goal block that sits
        # under another goal (`goal PATH G<n> --parent G<m>`): a later
        # block of the same goal is its revision, not a side goal.
        module Growth
            UNOPENED = "unopened and untouched: drop it, or open it"
            SIDES = "%d side goals: split one into its own root, or close"
            STALE = "untouched with %d live threads under it: split one " \
                    "into its own root, or close"
            # What a piece's status says of a thread that is finished or
            # given up.
            SETTLED = %w[verified kept dropped obsolete].freeze

            module_function

            # The ids of the threads still to be worked: a goal not
            # marked done, a piece neither settled nor given up, an open
            # question, a noticed line neither done nor retired.
            def live(snapshot)
                tables = Tree::TABLES.except("U")
                rows = tables.flat_map do |kind, table|
                    snapshot[table].map { [kind, it] }
                end
                rows.select { |kind, row| alive?(kind, row) }
                    .to_set { |kind, row| Tree.id(kind, row) }
            end

            def alive?(kind, row)
                case kind
                when "G" then row[:done_at].nil?
                when "P" then !SETTLED.include?(row[:status])
                when "O" then row[:closed_at].nil?
                else Expiry.live?(row)
                end
            end

            # Each live noticed line and each planned piece untouched
            # for UNOPENED_MS: the unopened threads.
            def unopened(snapshot, entries, now)
                planned = snapshot.pieces.select { it[:status] == "planned" }
                ids = snapshot.live_noticed.map { Tree.id("Z", it) } +
                      planned.map { Tree.id("P", it) }
                ids.filter_map do |id|
                    next unless idle?(entries[id], now, UNOPENED_MS)

                    Flag.new("unopened-untouched", id, UNOPENED)
                end
            end

            # Each goal with more than SIDE_GOALS live goals under it.
            def sides(entries, live)
                goals = entries.values.select { it.id.start_with?("G") }
                children = children_of(entries)
                goals.filter_map do |goal|
                    count = below(children, live, goal.id)
                            .count { it.start_with?("G") }
                    next unless count > SIDE_GOALS

                    Flag.new("side-goals", goal.id, format(SIDES, count))
                end
            end

            # Each thread untouched for STALE_MS with a live thread
            # directly under it.
            def stale(entries, live, now)
                children = children_of(entries)
                entries.values.filter_map do |entry|
                    next unless idle?(entry, now, STALE_MS)

                    count = below(children, live, entry.id).size
                    next if count.zero?

                    Flag.new("thread-untouched", entry.id, format(STALE, count))
                end
            end

            # The entries by the thread they sit under, in the entries' order.
            def children_of(entries) = entries.values.group_by(&:parent)

            # The ids of the live threads directly under ID, CHILDREN being
            # children_of the entries.
            def below(children, live, id)
                children.fetch(id, []).map(&:id).select { live.include?(it) }
            end

            def idle?(entry, now, limit)
                !entry.nil? && now - entry.touched_at >= limit
            end
        end
    end
end
