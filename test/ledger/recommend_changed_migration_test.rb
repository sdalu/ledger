# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"

# Migration 030 on a copy of a journal at schema 28 whose question holds
# a recommendation: the question is kept as it was, with no change
# recorded, and a later change is stored on it.
class RecommendChangedMigrationTest < Minitest::Test
    def setup
        @dir = Dir.mktmpdir("ledger-migration-test")
        @original = File.join(@dir, "journal.db")
        Sequel.extension :migration
        build(@original)
        @copy = File.join(@dir, "copy.db")
        FileUtils.cp(@original, @copy)
        @db = Sequel.sqlite(@copy, foreign_keys: true)
        migrate(@db)
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    def test_the_schema_moves_to_the_migration
        assert_equal 30, @db[Ledger::Journal::SCHEMA_TABLE].get(:version)
    end

    def test_a_question_is_kept_with_no_change_recorded
        assert_equal ["a, first", nil, nil],
                     @db[:questions].get(%i[recommend recommend_was
                                            recommend_reason])
    end

    def test_a_later_change_is_stored_and_the_original_is_untouched
        @db[:questions].update(recommend_was: "a, first",
                               recommend_reason: "moved")

        assert_equal "moved", @db[:questions].get(:recommend_reason)
        original = Sequel.sqlite(@original)
        assert_equal 28, original[Ledger::Journal::SCHEMA_TABLE].get(:version)
        original.disconnect
    end

    private

    def migrate(db, target = nil)
        Sequel::Migrator.run(db, Ledger::Journal::MIGRATIONS,
                             table: Ledger::Journal::SCHEMA_TABLE, target:)
    end

    def build(path)
        db = Sequel.sqlite(path, foreign_keys: true)
        migrate(db, 28)
        ledger = db[:ledgers].insert(place: "/work/one", name: "",
                                     project: "one", created_at: 0)
        db[:questions].insert(ledger_id: ledger, n: 1, title: "t",
                              detail: "d?", recommend: "a, first")
        db.disconnect
    end
end
