# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"

# Migration 026 on a journal written before it, a copy of one at schema
# 25: the pieces kept as they were, the context column empty.
class PieceContextMigrationTest < Minitest::Test
    def setup
        @dir = Dir.mktmpdir("ledger-migration-test")
        @db = Sequel.sqlite(File.join(@dir, "journal.db"),
                            foreign_keys: true)
        Sequel.extension :migration
        migrate(25)
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    def test_the_schema_moves_up_one_version
        assert_equal 25, @db[Ledger::Journal::SCHEMA_TABLE].get(:version)
        migrate(26)

        assert_equal 26, @db[Ledger::Journal::SCHEMA_TABLE].get(:version)
    end

    def test_a_piece_is_kept_with_no_context
        insert_piece
        migrate

        assert_equal ["t", nil], @db[:pieces].get(%i[title context])
        assert_equal 1, @db[:pieces].count
    end

    def test_a_later_piece_holds_one
        insert_piece
        migrate
        @db[:pieces].update(context: "seen today")

        assert_equal "seen today", @db[:pieces].get(:context)
    end

    private

    def insert_piece
        ledger = @db[:ledgers].insert(place: "/work/one", name: "",
                                      project: "one", created_at: 0)
        @db[:pieces].insert(ledger_id: ledger, n: 1, status: "planned",
                            model: "sonnet", effort: "low", dash: false,
                            title: "t")
    end

    def migrate(target = nil)
        Sequel::Migrator.run(@db, Ledger::Journal::MIGRATIONS,
                             table: Ledger::Journal::SCHEMA_TABLE, target:)
    end
end
