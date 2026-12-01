# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"

# Migration 029 on a journal written before it, a copy of one at schema
# 28: the outcomes kept as they were, `practice` now a kind, both checks
# still held.
class OutcomesPracticeMigrationTest < Minitest::Test
    def setup
        @dir = Dir.mktmpdir("ledger-migration-test")
        @db = Sequel.sqlite(File.join(@dir, "journal.db"),
                            foreign_keys: true)
        Sequel.extension :migration
        migrate(28)
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    def test_the_schema_moves_up_one_version
        assert_equal 28, @db[Ledger::Journal::SCHEMA_TABLE].get(:version)
        migrate(29)

        assert_equal 29, @db[Ledger::Journal::SCHEMA_TABLE].get(:version)
    end

    def test_a_row_is_kept_and_a_practice_row_is_accepted
        row = { at: 5, kind: "hook", rule: "finish", ref: "P1", detail: "d" }
        @db[:outcomes].insert(row)
        migrate(29)
        @db[:outcomes].insert(row.merge(kind: "practice", ref: nil))

        assert_equal [row.merge(id: 1, ledger_id: nil, session: nil)],
                     @db[:outcomes].where(kind: "hook").all
        assert_equal 2, @db[:outcomes].count
    end

    def test_both_checks_still_refuse
        migrate(29)

        assert_raises(Sequel::CheckConstraintViolation) do
            @db[:outcomes].insert(at: 1, kind: "other", rule: "r")
        end
        assert_raises(Sequel::CheckConstraintViolation) do
            @db[:outcomes].insert(at: 1, kind: "hook", rule: "r", ref: "x")
        end
    end

    private

    def migrate(target = nil)
        Sequel::Migrator.run(@db, Ledger::Journal::MIGRATIONS,
                             table: Ledger::Journal::SCHEMA_TABLE, target:)
    end
end
