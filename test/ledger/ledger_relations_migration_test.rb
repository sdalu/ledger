# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"
require_relative "../support/migration_run"

# Migration 035 on a copy of a journal at schema 34 holding two ledgers
# and a goal: the ledger_relations table made empty, the rows elsewhere
# kept, its CHECKs, keys and indexes held, the journal sound, down
# removing it, and the original file untouched.
class LedgerRelationsMigrationTest < Minitest::Test
    include MigrationRun

    def setup
        @dir = Dir.mktmpdir("ledger-migration-test")
        @original = File.join(@dir, "journal.db")
        Sequel.extension :migration
        build(@original)
        @copy = File.join(@dir, "copy.db")
        FileUtils.cp(@original, @copy)
        @db = connect(@copy)
        migrate_db(@db, 35)
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    def test_the_schema_moves_to_the_migration
        assert_equal 35, @db[Ledger::Journal::SCHEMA_TABLE].get(:version)
    end

    def test_the_table_is_made_empty_and_the_rows_elsewhere_are_kept
        assert_empty @db[:ledger_relations].all
        assert_equal 3, @db[:ledgers].count
        assert_equal %w[G], @db[:goals].select_map(:title)
    end

    def test_a_relation_takes_parent_or_related
        relate(@one, @two, "parent")
        relate(@one, @three, "related")
        assert_raises(Sequel::CheckConstraintViolation) do
            relate(@two, @one, "child")
        end
    end

    def test_a_ledger_is_no_relation_of_itself
        assert_raises(Sequel::CheckConstraintViolation) do
            relate(@one, @one, "related")
        end
    end

    def test_a_goal_belongs_to_a_parent_link_only
        relate(@one, @two, "parent", goal: @goal)
        assert_raises(Sequel::CheckConstraintViolation) do
            relate(@one, @three, "related", goal: @goal)
        end
    end

    def test_a_ledger_has_one_parent_and_one_link_to_another
        relate(@one, @two, "parent")
        assert_raises(Sequel::UniqueConstraintViolation) do
            relate(@one, @three, "parent")
        end
        relate(@one, @three, "related")
        assert_raises(Sequel::UniqueConstraintViolation) do
            relate(@one, @three, "related")
        end
    end

    def test_a_relation_points_at_a_ledger_that_exists
        assert_raises(Sequel::ForeignKeyConstraintViolation) do
            relate(@one, 99, "parent")
        end
    end

    def test_the_rows_that_point_at_a_ledger_go_with_it
        relate(@one, @three, "related")
        @db[:ledgers].where(id: @three).delete

        assert_empty @db[:ledger_relations].all
    end

    def test_the_journal_is_sound
        assert_equal [["ok"]], @db.fetch("PRAGMA integrity_check").map(&:values)
        assert_empty @db.fetch("PRAGMA foreign_key_check").all
    end

    def test_down_removes_the_table
        migrate_db(@db, 34)

        refute @db.table_exists?(:ledger_relations)
    end

    def test_the_original_journal_is_untouched
        original = connect(@original)

        assert_equal 34, original[Ledger::Journal::SCHEMA_TABLE].get(:version)
        refute original.table_exists?(:ledger_relations)
    ensure
        original&.disconnect
    end

    private

    def relate(from, other, kind, goal: nil)
        @db[:ledger_relations].insert(ledger_id: from, other_id: other, kind:,
                                      goal_id: goal)
    end

    # A journal at schema 34: three ledgers, the first with a goal.
    def build(path)
        db = connect(path)
        migrate_db(db, 34)
        @one, @two, @three = %w[one two three].map { ledger(db, it) }
        @goal = db[:goals].insert(ledger_id: @one, n: 1, stamp: "s", title: "G",
                                  short: "g", quote: "q", date: "2026-12-25",
                                  revised: false)
    ensure
        db&.disconnect
    end

    def ledger(db, name)
        db[:ledgers].insert(place: "/work/#{name}", name: "", project: name,
                            created_at: 0)
    end
end
