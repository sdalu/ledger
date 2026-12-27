# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"
require_relative "../support/migration_run"

# Migration 037 on a journal written before it: the noticed lines kept as
# they were and not kept, an empty reason refused.
class NoticedKeptMigrationTest < Minitest::Test
    include MigrationRun

    def setup
        @dir = Dir.mktmpdir("ledger-migration-test")
        @db = Sequel.sqlite(File.join(@dir, "journal.db"),
                            foreign_keys: true)
        Sequel.extension :migration
        migrate(36)
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    def test_the_lines_are_kept_as_they_were_and_not_kept
        @db[:noticed].insert(ledger_id:, line: "- c")
        migrate

        assert_equal ["- c", nil], @db[:noticed].get(%i[line kept_why])
    end

    def test_a_reason_is_stored
        migrate
        @db[:noticed].insert(ledger_id:, line: "- c", kept_why: "later")

        assert_equal "later", @db[:noticed].get(:kept_why)
    end

    def test_an_empty_reason_is_refused
        migrate

        assert_raises(Sequel::ConstraintViolation) do
            @db[:noticed].insert(ledger_id:, line: "- c", kept_why: "")
        end
    end

    private

    def ledger_id
        @ledger_id ||= @db[:ledgers].insert(place: "/work/one", name: "",
                                            project: "one", created_at: 0)
    end
end
