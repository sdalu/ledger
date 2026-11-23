# frozen_string_literal: true

require "stringio"

require_relative "waker_helper"
require "ledger/cli"

# A write that commits records its session for the waker (docs/journal.md,
# section 8): the sessions row upserted, the ledger added to its links,
# outside the event, so undo never takes it back.
class SessionRecordTest < WakerCase
    OTHER = "/work/gamma/.claude/LEDGER.md"

    def setup
        super
        # setup's s-idle is not the session under test.
        db[:session_stops].delete
        db[:session_ledgers].delete
        db[:sessions].delete
        @other = @journal.create_ledger(OTHER, project: "gamma")
        ENV["CLAUDE_CODE_SESSION_ID"] = "s-new"
        ENV["CLAUDE_CODE_MESSAGING_SOCKET"] = "/tmp/cc/9.sock"
    end

    def put(address = ADDRESS, **)
        Ledger::Write.run(@journal, address, "piece", [], **) do |change|
            piece(change)
        end
    end

    def undo
        err = StringIO.new
        code = Ledger::CLI.run(["undo", ADDRESS], out: StringIO.new, err:)
        assert_equal 0, code, err.string
    end

    def links = db[:session_ledgers].select_map(%i[session_id ledger_id])

    def test_a_write_records_the_session_and_links_the_ledger
        put
        row = db[:sessions].first

        assert_equal ["s-new", "/tmp/cc/9.sock", "/work/alpha"],
                     row.values_at(:session_id, :socket, :cwd)
        assert_operator row[:at], :>, 0
        assert_equal [["s-new", @ledger[:id]]], links
    end

    def test_the_cwd_is_the_place_without_its_claude_directory
        put(OTHER)

        assert_equal "/work/gamma", db[:sessions].get(:cwd)
    end

    def test_a_second_write_to_another_ledger_adds_a_link_and_keeps_the_first
        put
        put(OTHER)
        put

        assert_equal 1, db[:sessions].count
        assert_equal [["s-new", @ledger[:id]], ["s-new", @other[:id]]].sort,
                     links.sort
    end

    def test_a_dry_run_records_nothing
        put(dry: true)

        assert_empty db[:sessions].all
        assert_empty links
    end

    def test_a_refused_write_records_nothing
        assert_raises(Ledger::Refused) do
            Ledger::Write.run(@journal, ADDRESS, "piece", []) do
                raise Ledger::Refused, "no"
            end
        end

        assert_empty db[:sessions].all
    end

    def test_a_write_without_a_session_records_nothing
        ENV.delete("CLAUDE_CODE_SESSION_ID")
        put

        assert_empty db[:sessions].all
    end

    def test_an_error_in_the_record_never_fails_the_write
        db.drop_table(:session_ledgers)

        refute_nil put.event
        assert_equal 1, db[:events].where(command: "piece").count
    end

    def test_undo_leaves_the_session_row
        put
        undo

        assert_equal 0, db[:pieces].count
        assert_equal [["s-new", @ledger[:id]]], links
        assert_equal ["s-new"], db[:sessions].select_map(:session_id)
    end

    def test_the_waker_finds_a_session_that_started_before_its_ledger
        ENV["CLAUDE_CODE_MESSAGING_SOCKET"] = File.join(@sockets, "s.sock")
        put
        db[:session_stops].insert(session_id: "s-new", at: NOW - (11 * MINUTE))
        @claude.listed = { "s-new" => IDLE }
        entry
        pass

        assert_equal [%w[socket posted]], ways
        assert_equal 1, received.size
    end
end
