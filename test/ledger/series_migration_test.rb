# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"
require_relative "../support/migration_run"

# Migration 034 on a copy of a journal at schema 33 holding two ledgers:
# the series_words table made empty, the rows elsewhere kept, its own
# checks held, the journal sound, down removing it, and the original file
# untouched.
class SeriesMigrationTest < Minitest::Test
    include MigrationRun

    def setup
        @dir = Dir.mktmpdir("ledger-migration-test")
        @original = File.join(@dir, "journal.db")
        Sequel.extension :migration
        build(@original)
        @copy = File.join(@dir, "copy.db")
        FileUtils.cp(@original, @copy)
        @db = connect(@copy)
        migrate_db(@db, 34)
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    def test_the_schema_moves_to_the_migration
        assert_equal 34, @db[Ledger::Journal::SCHEMA_TABLE].get(:version)
    end

    def test_the_table_is_made_empty_and_the_rows_elsewhere_are_kept
        assert_empty @db[:series_words].all
        assert_equal 2, @db[:ledgers].count
        assert_equal ["P"], @db[:pieces].select_map(:title)
    end

    def test_a_series_row_takes_commit_push_or_both
        %w[commit push commit,push].each_with_index do |words, at|
            row(position: at, words:)
        end
        assert_equal 3, @db[:series_words].count
        assert_raises(Sequel::CheckConstraintViolation) do
            row(position: 9, words: "deploy")
        end
    end

    def test_a_quote_is_not_empty_and_a_piece_is_named_once_per_series
        assert_raises(Sequel::CheckConstraintViolation) do
            row(position: 0, quote: "")
        end
        event = new_event
        row(position: 0, event:)
        assert_raises(Sequel::UniqueConstraintViolation) do
            row(position: 1, event:)
        end
    end

    def test_the_journal_is_sound
        assert_equal [["ok"]], @db.fetch("PRAGMA integrity_check").map(&:values)
        assert_empty @db.fetch("PRAGMA foreign_key_check").all
    end

    def test_down_removes_the_table
        migrate_db(@db, 33)

        refute @db.table_exists?(:series_words)
    end

    def test_the_original_journal_is_untouched
        original = connect(@original)

        assert_equal 33, original[Ledger::Journal::SCHEMA_TABLE].get(:version)
        refute original.table_exists?(:series_words)
    ensure
        original&.disconnect
    end

    private

    def new_event
        @db[:events].insert(ledger_id: @one, at: 0, actor: "cli",
                            command: "word", argv: "[]")
    end

    def row(position:, words: "commit", quote: "commit P1", event: new_event)
        @db[:series_words].insert(ledger_id: @one, event_id: event, position:,
                                  piece_id: @db[:pieces].get(:id), words:,
                                  quote:)
    end

    # A journal at schema 33: two ledgers, the first with a piece.
    def build(path)
        db = connect(path)
        migrate_db(db, 33)
        @one, @two = %w[one two].map { ledger(db, it) }
        db[:pieces].insert(ledger_id: @one, n: 1, status: "planned",
                           model: "sonnet", effort: "low", dash: false,
                           title: "P")
    ensure
        db&.disconnect
    end

    def ledger(db, name)
        db[:ledgers].insert(place: "/work/#{name}", name: "", project: name,
                            created_at: 0)
    end
end
