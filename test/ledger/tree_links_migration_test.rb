# frozen_string_literal: true

require_relative "../support/tree_migration_case"

# What migration 033 does to the links table of a copy of a journal at
# schema 32: the parent edge taken between items, a wrong end refused,
# one parent an item, the older edges still taken, and down putting the
# CHECK back and clearing what the migration wrote.
class TreeLinksMigrationTest < Minitest::Test
    include TreeMigrationCase

    def test_the_links_take_a_parent_edge_between_items
        parent_link("P", @piece, "G", @goal)
        parent_link("Z", @noticed, "P", @piece)

        assert_equal 2, @db[:links].where(kind: "parent").count
    end

    def test_the_links_refuse_a_parent_edge_from_or_to_a_wrong_kind
        [%w[X 1 G 1], %w[P 1 U 1], %w[P 1 Z 1], %w[U 1 G 1]].each do |ends|
            assert_raises(Sequel::CheckConstraintViolation) do
                parent_link(ends[0], ends[1].to_i, ends[2], ends[3].to_i)
            end
        end
    end

    def test_an_item_has_one_parent
        parent_link("P", @piece, "G", @goal)

        assert_raises(Sequel::UniqueConstraintViolation) do
            parent_link("P", @piece, "O", @question)
        end
    end

    def test_the_older_edges_are_still_taken
        @db[:links].insert(ledger_id: @one, kind: "answers", from_kind: "X",
                           from_row: 1, to_kind: "O", to_row: @question,
                           event_id: @event)

        assert_equal 1, @db[:links].where(kind: "answers").count
    end

    def test_down_removes_the_table_the_edges_and_the_event_rows
        parent_link("P", @piece, "G", @goal)
        @db[:event_rows].insert(event_id: @event, tbl: "tree", row_id: 1,
                                after: "{}")
        migrate_db(@db, 32)

        refute @db.table_exists?(:tree)
        assert_equal [0, 0], [@db[:links].where(kind: "parent").count,
                              @db[:event_rows].where(tbl: "tree").count]
        assert_raises(Sequel::CheckConstraintViolation) do
            parent_link("P", @piece, "G", @goal)
        end
    end
end
