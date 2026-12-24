# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"
require_relative "../support/migration_run"

# Migration 032 on a copy of a journal at schema 31 holding two ledgers:
# the asks table made, each ledger's `U` counter at zero, the other
# counters and rows kept, the counters taking `U` and no other new kind,
# the asks' own checks held, the journal sound, down undoing it, and the
# original file untouched.
class AsksMigrationTest < Minitest::Test
    include MigrationRun

    def setup
        @dir = Dir.mktmpdir("ledger-migration-test")
        @original = File.join(@dir, "journal.db")
        Sequel.extension :migration
        build(@original)
        @copy = File.join(@dir, "copy.db")
        FileUtils.cp(@original, @copy)
        @db = connect(@copy)
        migrate_db(@db, 32)
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    def test_the_schema_moves_to_the_migration
        assert_equal 32, @db[Ledger::Journal::SCHEMA_TABLE].get(:version)
    end

    def test_each_ledger_gets_a_u_counter_at_zero_and_the_others_are_kept
        assert_equal [0, 0], @db[:counters].where(kind: "U").select_map(:last)
        assert_equal 3, @db[:counters].where(ledger_id: @one, kind: "P")
                                      .get(:last)
        assert_equal 18, @db[:counters].count
    end

    def test_the_counters_take_u_and_no_other_new_kind
        @db[:counters].where(kind: "U", ledger_id: @one).update(last: 2)
        assert_raises(Sequel::CheckConstraintViolation) do
            @db[:counters].insert(ledger_id: @one, kind: "A")
        end
    end

    def test_rows_elsewhere_are_kept
        assert_equal 2, @db[:ledgers].count
        assert_equal ["P"], @db[:pieces].select_map(:title)
    end

    def test_the_journal_is_sound
        assert_equal [["ok"]], @db.fetch("PRAGMA integrity_check").map(&:values)
        assert_empty @db.fetch("PRAGMA foreign_key_check").all
    end

    def test_down_removes_the_table_the_counters_and_the_events_rows
        ask_event_row
        migrate_db(@db, 31)

        refute @db.table_exists?(:asks)
        assert_equal [16, 0], [@db[:counters].count,
                               @db[:event_rows].where(tbl: "asks").count]
        assert_raises(Sequel::CheckConstraintViolation) do
            @db[:counters].insert(ledger_id: @one, kind: "U")
        end
    end

    def test_the_original_journal_is_untouched
        original = connect(@original)

        assert_equal 31, original[Ledger::Journal::SCHEMA_TABLE].get(:version)
        refute original.table_exists?(:asks)
    ensure
        original&.disconnect
    end

    private

    # An ask and the event row that wrote it.
    def ask_event_row
        id = @db[:asks].insert(ledger_id: @one, n: 1, title: "t", quote: "q",
                               asked_at: 1)
        event = @db[:events].insert(ledger_id: @one, at: 0, actor: "cli",
                                    command: "user-ask", argv: "[]")
        @db[:event_rows].insert(event_id: event, tbl: "asks", row_id: id,
                                after: "{}")
    end

    # A journal at schema 31: two ledgers, the first with a piece.
    def build(path)
        db = connect(path)
        migrate_db(db, 31)
        @one, @two = %w[one two].map { ledger(db, it) }
        db[:pieces].insert(ledger_id: @one, n: 1, status: "planned",
                           model: "sonnet", effort: "low", dash: false,
                           title: "P")
    ensure
        db&.disconnect
    end

    def ledger(db, name)
        id = db[:ledgers].insert(place: "/work/#{name}", name: "",
                                 project: name, created_at: 0)
        %w[P O D C F N X G].each do |kind|
            db[:counters].insert(ledger_id: id, kind:,
                                 last: kind == "P" ? 3 : 0)
        end
        id
    end
end
