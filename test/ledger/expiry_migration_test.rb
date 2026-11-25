# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"

# Migration 023 on a journal written before it: the facts and noticed
# lines kept as they were and live, the expiry columns empty.
class ExpiryMigrationTest < Minitest::Test
    COLUMNS = %i[until_piece_id until_kind done_event_id retired_event_id
                 retired_why].freeze

    def setup
        @dir = Dir.mktmpdir("ledger-migration-test")
        @db = Sequel.sqlite(File.join(@dir, "journal.db"),
                            foreign_keys: true)
        Sequel.extension :migration
        migrate(22)
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    def test_the_lines_are_kept_and_live
        @db[:facts].insert(ledger_id:, n: 1, text: "a", pointer: "b")
        @db[:noticed].insert(ledger_id:, line: "- c")
        migrate

        assert_equal [nil] * COLUMNS.size, @db[:facts].get(COLUMNS)
        assert_equal [nil] * COLUMNS.size, @db[:noticed].get(COLUMNS)
    end

    def test_the_words_are_kept
        @db[:facts].insert(ledger_id:, n: 1, text: "a", pointer: "b")
        migrate

        assert_equal %w[a b], @db[:facts].get(%i[text pointer])
    end

    private

    def ledger_id
        @ledger_id ||= @db[:ledgers].insert(place: "/work/one", name: "",
                                            project: "one", created_at: 0)
    end

    def migrate(target = nil)
        Sequel::Migrator.run(@db, Ledger::Journal::MIGRATIONS,
                             table: Ledger::Journal::SCHEMA_TABLE, target:)
    end
end
