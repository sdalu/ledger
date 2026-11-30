# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"

# Migration 027 on a copy of a journal at schema 26 that holds
# assumptions: the three tables gone, their event rows and each A counter
# deleted, every other row kept, the journal sound, and the original
# file untouched.
class DropAssumptionsMigrationTest < Minitest::Test
    TABLES = %i[assumptions assumption_sees assumption_links].freeze

    def setup
        @dir = Dir.mktmpdir("ledger-migration-test")
        @original = File.join(@dir, "journal.db")
        Sequel.extension :migration
        build(@original)
        @copy = File.join(@dir, "copy.db")
        FileUtils.cp(@original, @copy)
        @db = connect(@copy)
        migrate(@db, 27)
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    def test_the_schema_moves_up_one_version
        assert_equal 27, @db[Ledger::Journal::SCHEMA_TABLE].get(:version)
    end

    def test_the_assumptions_tables_are_gone
        TABLES.each { refute @db.table_exists?(it), "#{it} is still there" }
    end

    def test_the_a_counter_is_gone_and_the_others_kept
        assert_equal %w[C D F G N O P X],
                     @db[:counters].select_map(:kind).sort
        assert_equal 3, @db[:counters].where(kind: "P").get(:last)
    end

    def test_the_counters_take_no_a_any_more
        assert_raises(Sequel::CheckConstraintViolation) do
            @db[:counters].insert(ledger_id: @ledger, kind: "A")
        end
    end

    def test_event_rows_of_the_tables_go_and_the_others_stay
        assert_equal ["pieces"], @db[:event_rows].select_map(:tbl)
    end

    def test_rows_elsewhere_are_kept
        assert_equal 1, @db[:ledgers].count
        assert_equal ["P"], @db[:pieces].select_map(:title)
        assert_equal ["t"], @db[:facts].select_map(:text)
        assert_equal 2, @db[:events].count
    end

    def test_the_journal_is_sound
        checked = @db.fetch("PRAGMA integrity_check").map(&:values)

        assert_equal [["ok"]], checked
        assert_empty @db.fetch("PRAGMA foreign_key_check").all
    end

    def test_the_original_journal_still_holds_its_assumption
        original = connect(@original)

        assert_equal 1, original[:assumptions].count
        assert_equal 1, original[:counters].where(kind: "A").count
    ensure
        original&.disconnect
    end

    private

    def connect(path) = Sequel.sqlite(path, foreign_keys: true)

    def migrate(db, target = nil)
        Sequel::Migrator.run(db, Ledger::Journal::MIGRATIONS,
                             table: Ledger::Journal::SCHEMA_TABLE, target:)
    end

    # A journal at schema 26 with one ledger and its rows.
    def build(path)
        db = connect(path)
        migrate(db, 26)
        @ledger = ledger(db)
        assume(db, *rows(db))
    ensure
        db&.disconnect
    end

    # [a piece's id, a fact's id] of the ledger.
    def rows(db)
        [db[:pieces].insert(ledger_id: @ledger, n: 1, status: "planned",
                            model: "sonnet", effort: "low", dash: false,
                            title: "P"),
         db[:facts].insert(ledger_id: @ledger, n: 1, text: "t",
                           pointer: "p")]
    end

    # The ledger with its counters, P at 3 and A at 0.
    def ledger(db)
        id = db[:ledgers].insert(place: "/work/one", name: "",
                                 project: "one", created_at: 0)
        %w[P O D C F N X G A].each do |kind|
            db[:counters].insert(ledger_id: id, kind:,
                                 last: kind == "P" ? 3 : 0)
        end
        id
    end

    # An assumption linked to the piece and the fact, and the events
    # that wrote it and the piece.
    def assume(db, piece, fact)
        id = db[:assumptions].insert(ledger_id: @ledger, n: 1, text: "t",
                                     check: "c", state: "open")
        db[:assumption_sees].insert(assumption_id: id, position: 0,
                                    fact_id: fact)
        db[:assumption_links].insert(assumption_id: id, piece_id: piece)
        event(db, id, "assumptions", "assume")
        event(db, piece, "pieces", "piece")
    end

    def event(db, row, table, command)
        id = db[:events].insert(ledger_id: @ledger, at: 0, actor: "cli",
                                command:, argv: "[]")
        db[:event_rows].insert(event_id: id, tbl: table, row_id: row,
                               after: "{}")
    end
end
