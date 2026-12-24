# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"
require_relative "migration_run"

# A copy of a journal at schema 32 migrated to 33, for the tests of
# migration 033: a ledger (created at 10) with a goal, a piece written by
# two events (the last at 700), a question, an ask and a noticed line,
# the original file kept to show it untouched.
module TreeMigrationCase
    include MigrationRun

    def setup
        @dir = Dir.mktmpdir("ledger-migration-test")
        @original = File.join(@dir, "journal.db")
        Sequel.extension :migration
        build(@original)
        @copy = File.join(@dir, "copy.db")
        FileUtils.cp(@original, @copy)
        @db = connect(@copy)
        migrate_db(@db, 33)
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    private

    def parent_link(from, from_row, to, to_row)
        @db[:links].insert(ledger_id: @one, kind: "parent", from_kind: from,
                           from_row:, to_kind: to, to_row:, event_id: @event)
    end

    def build(path)
        db = connect(path)
        migrate_db(db, 32)
        @one = db[:ledgers].insert(place: "/work/one", name: "", project: "one",
                                   created_at: 10)
        items(db)
        events(db)
    ensure
        db&.disconnect
    end

    def items(db)
        @goal = db[:goals].insert(ledger_id: @one, n: 1, stamp: "s",
                                  date: "2026-12-24", revised: false,
                                  quote: "q")
        @piece = db[:pieces].insert(ledger_id: @one, n: 1, status: "planned",
                                    model: "sonnet", effort: "low", dash: false,
                                    title: "P")
        more(db)
    end

    def more(db)
        @question = db[:questions].insert(ledger_id: @one, n: 1, title: "O",
                                          detail: "d?")
        @ask = db[:asks].insert(ledger_id: @one, n: 1, title: "t", quote: "q",
                                asked_at: 1)
        @noticed = db[:noticed].insert(ledger_id: @one, line: "- z")
    end

    # The piece is written at 500 and 700; the others at 700; the goal by
    # no event.
    def events(db)
        [500, 700].each do |at|
            @event = db[:events].insert(ledger_id: @one, at:, actor: "cli",
                                        command: "piece", argv: "[]")
            written(db, "pieces", @piece)
        end
        { "questions" => @question, "asks" => @ask,
          "noticed" => @noticed }.each { |table, row| written(db, table, row) }
    end

    def written(db, table, row)
        db[:event_rows].insert(event_id: @event, tbl: table, row_id: row,
                               after: "{}")
    end
end
