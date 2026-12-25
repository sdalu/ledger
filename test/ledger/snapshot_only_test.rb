# frozen_string_literal: true

require_relative "helper"
require "ledger/snapshot"

# A reader that needs few tables asks for those alone.
class SnapshotOnlyTest < JournalTest
    def test_the_tables_asked_for_are_the_rows_of_a_whole_read
        write("touch") { |change| piece(change) }
        whole = Ledger::Snapshot.read(db, @ledger[:id])
        part = Ledger::Snapshot.read(db, @ledger[:id], only: %i[pieces goals])

        assert_equal whole.pieces, part.pieces
        assert_equal whole.goals, part.goals
    end

    def test_a_table_not_asked_for_is_refused
        part = Ledger::Snapshot.read(db, @ledger[:id], only: %i[pieces])

        assert_raises(KeyError) { part.piece_diffs }
    end
end
