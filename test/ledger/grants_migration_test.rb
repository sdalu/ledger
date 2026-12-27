# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"
require_relative "../support/migration_run"

# Migration 038 on a journal written before it: the ledgers as they were
# with no grant, one grant per ledger, only the actions a grant covers.
class GrantsMigrationTest < Minitest::Test
    include MigrationRun

    def setup
        @dir = Dir.mktmpdir("ledger-migration-test")
        @db = Sequel.sqlite(File.join(@dir, "journal.db"),
                            foreign_keys: true)
        Sequel.extension :migration
        migrate(37)
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    def test_a_ledger_written_before_has_no_grant
        ledger_id
        migrate

        assert_empty @db[:grants].all
        assert_equal 1, @db[:ledgers].count
    end

    def test_a_grant_is_stored_with_its_last_day
        migrate
        grant("commit,push", "2026-12-31")

        assert_equal [["commit,push", "2026-12-31"]],
                     @db[:grants].select_map(%i[actions until_date])
    end

    def test_a_grant_may_have_no_end
        migrate
        grant("merge", nil)

        assert_nil @db[:grants].get(:until_date)
    end

    def test_one_grant_per_ledger
        migrate
        grant("commit", nil)

        assert_raises(Sequel::ConstraintViolation) { grant("push", nil) }
    end

    def test_no_other_action_is_stored
        migrate

        ["rebase", "commit,rebase", "push,commit", "", "commit, push"]
            .each do |actions|
            assert_raises(Sequel::ConstraintViolation, actions) do
                grant(actions, nil)
            end
        end
    end

    def test_a_last_day_is_a_date
        migrate

        assert_raises(Sequel::ConstraintViolation) { grant("commit", "soon") }
    end

    def test_it_is_undone_to_the_version_before
        migrate
        migrate(37)

        refute @db.table_exists?(:grants)
    end

    private

    def ledger_id
        @ledger_id ||= @db[:ledgers].insert(place: "/work/one", name: "",
                                            project: "one", created_at: 0)
    end

    def grant(actions, until_date)
        event = @db[:events].insert(ledger_id:, at: 0, actor: "cli",
                                    command: "allow", argv: "[]")
        @db[:grants].insert(ledger_id:, actions:, until_date:,
                            event_id: event)
    end
end
