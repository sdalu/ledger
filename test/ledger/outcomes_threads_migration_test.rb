# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"
require_relative "../support/migration_run"

# Migration 031 on a copy of a journal written before it, at schema 30
# with outcomes of every older kind: the rows kept as they were, `threads`
# now a kind, both checks still held, the index made again; the original
# file untouched.
class OutcomesThreadsMigrationTest < Minitest::Test
    include MigrationRun

    ROWS = [{ at: 5, kind: "hook", rule: "finish", ref: "P1", detail: "d" },
            { at: 6, kind: "practice", rule: "status-label", ref: nil,
              detail: "t" },
            { at: 7, kind: "refusal", rule: "usage", ref: "O2",
              detail: nil }].freeze

    def setup
        @dir = Dir.mktmpdir("ledger-migration-test")
        @original = File.join(@dir, "journal.db")
        Sequel.extension :migration
        build(@original)
        @copy = File.join(@dir, "copy.db")
        FileUtils.cp(@original, @copy)
        @db = Sequel.sqlite(@copy, foreign_keys: true)
        migrate_db(@db, 31)
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    def test_the_schema_moves_to_the_migration
        assert_equal 31, @db[Ledger::Journal::SCHEMA_TABLE].get(:version)
    end

    def test_the_rows_are_kept_as_they_were
        kept = @db[:outcomes].order(:id).all.map { it.except(:id) }

        assert_equal ROWS.map { it.merge(ledger_id: nil, session: nil) }, kept
    end

    def test_a_threads_row_is_accepted
        @db[:outcomes].insert(at: 8, kind: "threads", rule: "asks.read-page")

        assert_equal 1, @db[:outcomes].where(kind: "threads").count
    end

    def test_both_checks_still_refuse
        assert_raises(Sequel::CheckConstraintViolation) do
            @db[:outcomes].insert(at: 1, kind: "other", rule: "r")
        end
        assert_raises(Sequel::CheckConstraintViolation) do
            @db[:outcomes].insert(at: 1, kind: "threads", rule: "r", ref: "x")
        end
    end

    def test_the_index_is_made_again
        names = @db.indexes(:outcomes).values.map { it[:columns] }

        assert_includes names, %i[ledger_id kind]
    end

    def test_down_drops_the_threads_rows_and_keeps_the_others
        @db[:outcomes].insert(at: 8, kind: "threads", rule: "asks.read-page")
        Sequel::Migrator.run(@db, Ledger::Journal::MIGRATIONS,
                             table: Ledger::Journal::SCHEMA_TABLE, target: 30)

        assert_equal %w[hook practice refusal],
                     @db[:outcomes].order(:id).select_map(:kind)
    end

    def test_the_original_is_untouched
        original = Sequel.sqlite(@original)

        assert_equal 30, original[Ledger::Journal::SCHEMA_TABLE].get(:version)
        original.disconnect
    end

    private

    def build(path)
        db = Sequel.sqlite(path, foreign_keys: true)
        migrate_db(db, 30)
        db[:outcomes].multi_insert(ROWS)
        db.disconnect
    end
end
