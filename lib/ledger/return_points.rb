# frozen_string_literal: true

require "ledger/tree"

module Ledger
    # What the tree says of a return point (docs/journal.md, section 1,
    # The tree), read off the snapshots of a write: an item that carries a
    # return point has it TAKEN when it is written after a child of it
    # ended, and IGNORED when a child ended and a day passed with the item
    # left unwritten. Detected from the rows alone: a child has ended when
    # it is a piece verified, kept, dropped or obsolete, a question
    # closed, a goal done, or an ask read, acted on or superseded; its end
    # time is its `tree` row's `touched_at` (every write of an item sets
    # it), and the item is unwritten since then when its own `touched_at`
    # is older.
    module ReturnPoints
        IGNORE_MS = 86_400_000
        PIECES = %w[verified kept dropped obsolete].freeze
        ASKS = %w[read acted-on superseded].freeze

        module_function

        # [[ref, detail]] of the items the write from BEFORE to AFTER took
        # the return point of: written by it, the return point unchanged,
        # a child ended in BEFORE since the item was last written.
        def taken(before, after)
            was = Tree.read(before)
            ended = ended(before)
            Tree.read(after).filter_map do |id, entry|
                old = was[id]
                next unless written?(old, entry)

                child = ended_child(was, ended, old)
                [id, "after #{child.id}"] if child
            end
        end

        # [[ref, detail]] of the items of SNAPSHOT whose return point has
        # stood IGNORE_MS since a child of theirs ended, NOW (ms) being
        # the time.
        def ignored(snapshot, now)
            tree = Tree.read(snapshot)
            ended = ended(snapshot)
            tree.values.select(&:return_point).filter_map do |entry|
                child = ended_child(tree, ended, entry)
                next unless child && now - child.touched_at >= IGNORE_MS

                [entry.id, "after #{child.id}"]
            end
        end

        # Whether ENTRY is OLD written again with its return point kept.
        def written?(old, entry)
            old&.return_point && entry.return_point == old.return_point &&
                entry.touched_at != old.touched_at
        end

        # The latest child of ENTRY, among TREE's, that ENDED holds and
        # that was written after the entry was.
        def ended_child(tree, ended, entry)
            tree.values.select do |child|
                child.parent == entry.id && ended.include?(child.id) &&
                    child.touched_at.to_i > entry.touched_at.to_i
            end.max_by(&:touched_at)
        end

        # The visible ids of the items of SNAPSHOT that have ended.
        def ended(snapshot)
            [*ids("P", snapshot.pieces) { PIECES.include?(it[:status]) },
             *ids("O", snapshot.questions) { it[:closed_at] },
             *ids("G", snapshot.goals) { it[:done_at] },
             *ids("U", snapshot.asks) { ASKS.include?(it[:state]) }]
        end

        # The visible ids of the ROWS of the item letter KIND that the
        # block holds.
        def ids(kind, rows, &) = rows.select(&).map { Tree.id(kind, it) }
    end
end
