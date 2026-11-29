# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"

# Migration 025 on a journal written before it: a captured diff kept as
# it was, the checkout and branch columns empty.
class PieceDiffCheckoutMigrationTest < Minitest::Test
    def setup
        @dir = Dir.mktmpdir("ledger-migration-test")
        @db = Sequel.sqlite(File.join(@dir, "journal.db"),
                            foreign_keys: true)
        Sequel.extension :migration
        migrate(24)
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    def test_a_captured_diff_is_kept_with_no_checkout
        insert_diff
        migrate

        assert_equal ["+x\n", nil, nil],
                     @db[:piece_diffs].get(%i[diff place branch])
    end

    def test_a_later_capture_holds_both
        insert_diff
        migrate
        @db[:piece_diffs].update(place: "/work/one", branch: "main")

        assert_equal %w[/work/one main], @db[:piece_diffs].get(%i[place branch])
    end

    private

    def insert_diff
        ledger = @db[:ledgers].insert(place: "/work/one", name: "",
                                      project: "one", created_at: 0)
        event = @db[:events].insert(ledger_id: ledger, at: 0, actor: "cli",
                                    command: "piece", argv: "[]")
        piece = @db[:pieces].insert(ledger_id: ledger, n: 1,
                                    status: "planned", model: "sonnet",
                                    effort: "low", dash: false, title: "t")
        @db[:piece_diffs].insert(piece_id: piece, event_id: event,
                                 tree: "a" * 40, repo: "r", diff: "+x\n",
                                 size: 3)
    end

    def migrate(target = nil)
        Sequel::Migrator.run(@db, Ledger::Journal::MIGRATIONS,
                             table: Ledger::Journal::SCHEMA_TABLE, target:)
    end
end
