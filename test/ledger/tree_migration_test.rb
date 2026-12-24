# frozen_string_literal: true

require_relative "../support/tree_migration_case"

# Migration 033 on a copy of a journal at schema 32 holding a ledger with
# one item of each kind and the events that wrote them: the tree table
# made and filled, an item's time that of its last event, its checks
# held, the journal sound, down undoing it, and the original file
# untouched. (The links' parent edge is TreeLinksMigrationTest's.)
class TreeMigrationTest < Minitest::Test
    include TreeMigrationCase

    def test_the_schema_moves_to_the_migration
        assert_equal 33, @db[Ledger::Journal::SCHEMA_TABLE].get(:version)
    end

    def test_every_item_gets_a_row_keyed_by_its_kind_and_id
        keys = @db[:tree].select_map(%i[item_kind item_id]).sort

        assert_equal [["G", @goal], ["O", @question], ["P", @piece],
                      ["U", @ask], ["Z", @noticed]], keys
    end

    def test_an_item_is_last_touched_at_its_last_event
        assert_equal 700, @db[:tree].where(item_kind: "P").get(:touched_at)
    end

    def test_an_item_no_event_wrote_takes_its_ledgers_time
        assert_equal 10, @db[:tree].where(item_kind: "G").get(:touched_at)
    end

    def test_the_new_fields_start_empty
        row = @db[:tree].where(item_kind: "P").first

        assert_equal [nil, nil, nil],
                     row.values_at(:next_step, :return_point, :trigger)
    end

    def test_a_row_is_one_per_item
        assert_raises(Sequel::UniqueConstraintViolation) do
            @db[:tree].insert(ledger_id: @one, item_kind: "P",
                              item_id: @piece, touched_at: 1)
        end
    end

    def test_the_tree_refuses_a_kind_and_an_empty_field
        [{ item_kind: "D" }, { next_step: "" },
         { return_point: "" }].each do |bad|
            assert_raises(Sequel::CheckConstraintViolation) do
                @db[:tree].insert(ledger_id: @one, item_id: 99, touched_at: 1,
                                  item_kind: "P", **bad)
            end
        end
    end

    def test_the_journal_is_sound
        assert_equal [["ok"]], @db.fetch("PRAGMA integrity_check").map(&:values)
        assert_empty @db.fetch("PRAGMA foreign_key_check").all
    end

    def test_the_original_journal_is_untouched
        original = connect(@original)

        assert_equal 32, original[Ledger::Journal::SCHEMA_TABLE].get(:version)
        refute original.table_exists?(:tree)
    ensure
        original&.disconnect
    end
end
