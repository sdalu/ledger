# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"
require_relative "../support/criterion_goal_journal"
require_relative "../support/migration_run"

# Migration 036 on a copy of a journal at schema 35: each criterion tied
# to the goal that was the latest when its event wrote it, none when the
# events do not say or no goal was written yet, the rows kept, the journal
# sound, down removing the column, and the original file untouched.
class CriterionGoalMigrationTest < Minitest::Test
    include MigrationRun
    include CriterionGoalJournal

    def setup
        @dir = Dir.mktmpdir("ledger-migration-test")
        @original = File.join(@dir, "journal.db")
        Sequel.extension :migration
        build(@original)
        @copy = File.join(@dir, "copy.db")
        FileUtils.cp(@original, @copy)
        @db = connect(@copy)
        migrate_db(@db, 36)
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    def test_the_schema_moves_to_the_migration
        assert_equal 36, @db[Ledger::Journal::SCHEMA_TABLE].get(:version)
    end

    def test_a_criterion_is_tied_to_the_goal_latest_when_it_was_written
        assert_equal ["g1", "g1", "g2", nil], tied(@one)
    end

    def test_a_criterion_written_with_its_goal_is_tied_to_it
        assert_equal ["g3"], tied(@two, only: "with")
    end

    def test_a_criterion_before_every_goal_or_unwritten_is_tied_to_none
        assert_equal [nil], tied(@two, only: "early")
        assert_equal [nil], tied(@one, only: "unwritten")
    end

    def test_no_criterion_takes_the_goal_of_another_ledger
        mine = @db[:goals].where(ledger_id: @two).select_map(:id)
        tied = @db[:criteria].where(ledger_id: @two).select_map(:goal_id)

        assert_empty tied.compact - mine
    end

    def test_the_rows_are_kept
        assert_equal 6, @db[:criteria].count
        assert_equal 3, @db[:goals].count
        assert_equal 2, @db[:ledgers].count
        assert_equal 8, @db[:events].count
        assert_equal 8, @db[:event_rows].count
    end

    def test_a_goal_that_goes_leaves_the_criterion_tied_to_none
        @db[:goals].where(id: @goal_of["g2"]).delete

        assert_equal [nil], tied(@one, only: "later")
    end

    def test_the_journal_is_sound
        assert_equal [["ok"]], @db.fetch("PRAGMA integrity_check").map(&:values)
        assert_empty @db.fetch("PRAGMA foreign_key_check").all
    end

    def test_down_removes_the_column
        migrate_db(@db, 35)

        refute_includes @db[:criteria].columns, :goal_id
        assert_equal 6, @db[:criteria].count
    end

    def test_the_original_journal_is_untouched
        original = connect(@original)

        assert_equal 35, original[Ledger::Journal::SCHEMA_TABLE].get(:version)
        refute_includes original[:criteria].columns, :goal_id
    ensure
        original&.disconnect
    end

    private

    # The goal each criterion of LEDGER is tied to, by title of the goal
    # (nil for none), in the order of its n; ONLY keeps the criterion
    # whose text is that.
    def tied(ledger, only: nil)
        names = @goal_of.invert
        rows = @db[:criteria].where(ledger_id: ledger).order(:n)
        rows = rows.where(Sequel.like(:text, "#{only}%")) if only
        rows.select_map(:goal_id).map { names[it] }
    end
end
