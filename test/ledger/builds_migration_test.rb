# frozen_string_literal: true

require "fileutils"
require "json"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"

# Migration 028 on a copy of a journal at schema 27 whose piece builds a
# question: the link moves to the question's `built_by_id`, `pieces`
# loses `builds_id` and keeps its checks, indexes and rows, the events
# written before are rewritten to the new shape, the journal is sound,
# and the original file is untouched.
class BuildsMigrationTest < Minitest::Test
    def setup
        @dir = Dir.mktmpdir("ledger-migration-test")
        @original = File.join(@dir, "journal.db")
        Sequel.extension :migration
        build(@original)
        @copy = File.join(@dir, "copy.db")
        FileUtils.cp(@original, @copy)
        @db = connect(@copy)
        # pinned: later migrations must not move what this test measures
        migrate(@db, 28)
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    def test_the_schema_moves_up_one_version
        assert_equal 28, @db[Ledger::Journal::SCHEMA_TABLE].get(:version)
    end

    def test_the_question_names_its_builder
        assert_equal [@builder, nil],
                     @db[:questions].order(:n).select_map(:built_by_id)
    end

    def test_pieces_lose_the_column_and_keep_their_rows
        columns = @db.schema(:pieces, reload: true).map(&:first)

        refute_includes columns, :builds_id
        assert_equal [[1, "builder"], [2, "other"]],
                     @db[:pieces].order(:n).select_map(%i[n title])
        assert_equal "waits", @db[:pieces].where(n: 2).get(:hold)
    end

    def test_the_checks_and_the_other_index_are_kept
        assert_raises(Sequel::CheckConstraintViolation) do
            @db[:pieces].where(n: 1).update(status: "nonsense")
        end
        names = @db.fetch("SELECT name FROM sqlite_master WHERE type = " \
                          "'index' AND tbl_name = 'pieces'").select_map(:name)

        assert_includes names, "pieces_ledger_id_status_index"
        refute_includes names, "pieces_builds_id_index"
    end

    def test_the_numbering_goes_on_after_the_last_piece
        id = @db[:pieces].insert(ledger_id: @ledger, n: 3, status: "planned",
                                 model: "sonnet", effort: "low", dash: false,
                                 title: "new")

        assert_operator id, :>, @other
    end

    def test_the_events_are_rewritten_to_the_new_shape
        rows = @db[:event_rows].order(:rowid).select_map(%i[tbl before after])
        pieces = rows.find { it[0] == "pieces" }
        questions = rows.find { it[0] == "questions" }

        refute JSON.parse(pieces[2]).key?("builds_id")
        assert_nil JSON.parse(questions[2]).fetch("built_by_id")
    end

    def test_the_journal_is_sound
        assert_equal [["ok"]], @db.fetch("PRAGMA integrity_check").map(&:values)
        assert_empty @db.fetch("PRAGMA foreign_key_check").all
        assert_equal [[1]], @db.fetch("PRAGMA foreign_keys").map(&:values)
    end

    def test_the_original_journal_still_holds_the_old_link
        original = connect(@original)

        assert_includes original[:pieces].columns, :builds_id
        assert_equal 1, original[:pieces].exclude(builds_id: nil).count
    ensure
        original&.disconnect
    end

    private

    def connect(path) = Sequel.sqlite(path, foreign_keys: true)

    def migrate(db, target = nil)
        Sequel::Migrator.run(db, Ledger::Journal::MIGRATIONS,
                             table: Ledger::Journal::SCHEMA_TABLE, target:)
    end

    # A journal at schema 27: P1 builds O1, P2 is held, O2 is built by
    # none.
    def build(path)
        db = connect(path)
        migrate(db, 27)
        @ledger = db[:ledgers].insert(place: "/work/one", name: "",
                                      project: "one", created_at: 0)
        @builder = piece(db, 1, "builder")
        @other = piece(db, 2, "other", hold: "waits")
        events(db, questions(db))
    ensure
        db&.disconnect
    end

    # Two questions, the first built by P1 (as 012 stored it); -> its id.
    def questions(db)
        first = db[:questions].insert(ledger_id: @ledger, n: 1, title: "q",
                                      detail: "d")
        db[:questions].insert(ledger_id: @ledger, n: 2, title: "r", detail: "d")
        db[:pieces].where(id: @builder).update(builds_id: first)
        first
    end

    def piece(db, n, title, **columns)
        db[:pieces].insert(ledger_id: @ledger, n:, status: "planned",
                           model: "sonnet", effort: "low", dash: false,
                           title:, **columns)
    end

    def events(db, question)
        id = db[:events].insert(ledger_id: @ledger, at: 0, actor: "cli",
                                command: "piece", argv: "[]")
        db[:event_rows].insert(event_id: id, tbl: "pieces", row_id: @builder,
                               after: { id: @builder, builds_id: question }
                                          .to_json)
        db[:event_rows].insert(event_id: id, tbl: "questions", row_id: question,
                               after: { id: question, by_id: nil }.to_json)
    end
end
