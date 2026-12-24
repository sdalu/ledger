# frozen_string_literal: true

module Ledger
    # What a write's handle (Change) does for the tree (TreeWrite): the
    # items it has marked written, and the rows it looks up by their
    # columns.
    module ChangeTree
        # The first row of TABLE in this ledger that has COLUMNS.
        def row(table, **columns)
            @db[table].where(ledger_id:, **columns).first
        end

        # Yields the item KIND and ID and the write's time once per item:
        # the block marks it written (TreeWrite). Not while `unmarked`.
        def touch(kind, id)
            @touched ||= Set.new
            yield id, at if !@unmarked && @touched.add?([kind, id])
        end

        # Runs the block with the rows it writes leaving no mark on their
        # items: a revert puts every row back as it was, the `tree` rows
        # among them, and a mark of its own would make the next of them
        # look changed.
        def unmarked
            @unmarked = true
            yield
        ensure
            @unmarked = false
        end
    end
end
