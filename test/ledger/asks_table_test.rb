# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger"
require_relative "../support/migration_run"

# The `asks` table of migration 032, row by row: the state a new ask
# starts in, the checks that refuse what no command writes, a row in each
# state, and one `n` per ledger.
class AsksTableTest < Minitest::Test
    include MigrationRun

    ASK = { title: "t", quote: "q", asked_at: 1 }.freeze

    def setup
        @dir = Dir.mktmpdir("ledger-asks-table-test")
        Sequel.extension :migration
        @db = connect(File.join(@dir, "journal.db"))
        migrate_db(@db)
        @one, @two = %w[one two].map do |name|
            @db[:ledgers].insert(place: "/work/#{name}", name: "",
                                 project: name, created_at: 0)
        end
    end

    def teardown
        @db.disconnect
        FileUtils.rm_rf(@dir)
    end

    def ask(**columns)
        @db[:asks].insert(ledger_id: @one, n: 1, **ASK, **columns)
    end

    def test_an_ask_starts_asked
        id = ask

        assert_equal ["asked", nil, nil], @db[:asks].where(id:)
                                                    .first
                                                    .values_at(:state, :answer,
                                                               :read_by)
    end

    def test_the_asks_checks_refuse_what_the_commands_never_write
        [{ title: "" }, { quote: "" }, { state: "lost" },
         { under_kind: "P" }, { under_kind: "D", under_id: 1 },
         { answer: "a" }, { answer: "", answered_at: 1 },
         { read_at: 1 }, { read_by: "page" }, { read_by: "sky", read_at: 1 },
         { state: "superseded" }].each do |bad|
            assert_raises(Sequel::CheckConstraintViolation, bad.to_s) do
                ask(**bad)
            end
        end
    end

    def test_a_row_in_each_state_is_accepted
        first = ask
        second = @db[:asks].insert(ledger_id: @one, n: 2, **ASK,
                                   state: "superseded", superseded_by: first)
        @db[:asks].insert(ledger_id: @one, n: 3, **ASK, state: "read",
                          answer: "a", answered_at: 2, read_at: 3,
                          read_by: "word", under_kind: "G", under_id: 1,
                          repeat_of: second)

        assert_equal 3, @db[:asks].count
    end

    def test_an_ask_number_is_unique_per_ledger
        ask
        assert_raises(Sequel::UniqueConstraintViolation) { ask }
        @db[:asks].insert(ledger_id: @two, n: 1, **ASK)
    end
end
