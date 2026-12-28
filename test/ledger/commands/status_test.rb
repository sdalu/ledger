# frozen_string_literal: true

require "json"

require_relative "helper"
require_relative "../../support/edit_record_file"
require_relative "../../support/noon_today"

# `status`: the status line, or its parts as JSON v1.
class StatusTest < CommandCase
    include NoonToday

    def test_the_line_is_printed_with_the_ledgers_last_write
        clock = Time.at(db[:events].max(:at) / 1000).strftime("%H:%M")

        assert_equal "Status (Build the thing) — criteria 0/1 · " \
                     "pieces 0/0 verified · written #{clock}\n",
                     ok("status", BETA)
    end

    def test_a_write_of_another_day_is_dated
        db[:events].update(at: Time.new(2026, 12, 20, 9, 5).to_i * 1000)

        assert_equal "Status (Build the thing) — criteria 0/1 · " \
                     "pieces 0/0 verified · written 2026-12-20 09:05\n",
                     ok("status", BETA)
    end

    # The session worked 25 minutes past the ledger's last write: its
    # edit record says so, and the line says since when, once recorded.
    def test_a_session_working_on_past_the_write_makes_the_line_stale
        written = noon_today
        db[:events].update(at: written)
        EditRecordFile.touch(@journal.path, "s-stale", written + (25 * 60_000))
        ENV["CLAUDE_CODE_SESSION_ID"] = "s-stale"

        assert_match(/ · written (\S+) · stale since \1$/, ok("status", BETA))
        ok("status", BETA)
        assert_equal ["freshness.stale-shown"], rules
    ensure
        ENV.delete("CLAUDE_CODE_SESSION_ID")
    end

    # The line names what waits on the user: one row per change of it
    # for the session, none when it names nothing.
    def test_the_waiting_clauses_shown_are_recorded_once_per_change
        ok("status", BETA)
        assert_empty waiting

        add_await("start")
        2.times { ok("status", BETA) }
        assert_equal ["your word: P1 (start)"], waiting

        add_await("commit")
        ok("status", BETA)
        assert_equal ["your word: P1 (start)",
                      "your word: P1 (start, commit)"], waiting
    end

    def add_await(word)
        Ledger::Write.run(@journal, BETA, "piece", []) do |change|
            id = change.row(:pieces, n: 1, ledger_id: @beta)&.fetch(:id) ||
                 piece(change)
            change.insert(:piece_awaits, piece_id: id, position: word.size,
                                         word:)
        end
    end

    def waiting
        db[:outcomes].where(rule: "replies.waiting-lines-shown").order(:id)
                     .select_map(:detail)
    end

    def rules = db[:outcomes].where(kind: "threads").select_map(:rule)

    # The title ahead of the counts leaves the close proposal read.
    def test_a_finished_ledger_proposes_to_close
        ok("criterion", BETA, "D1", "--text", "tests pass")
        ok("criterion", BETA, "D1", "--met", "ran it")
        doc = JSON.parse(ok("status", "--json", BETA))
        assert_match(/ verified · written \d\d:\d\d · done: propose close\z/,
                     doc["line"])
        assert doc["propose_close"]
    end

    def test_json_carries_the_parts
        doc = JSON.parse(ok("status", "--json", BETA))
        assert_equal [1, "status", [0, 1], false],
                     doc.values_at("schema", "kind", "criteria",
                                   "propose_close")
        assert_equal({ "verified" => 0, "live" => 0, "kept" => 0 },
                     doc["pieces"])
        keys = %w[out back blocked deferred stalled unsent waiting preparing
                  words from_viewer]

        assert_equal keys, doc.keys & keys
    end

    def test_json_names_each_deferred_piece_with_its_condition
        ok("piece", BETA, "new", "--title", "Judge the practices", "--route",
           "opus, effort: high", "--status", "deferred", "--until",
           "three closures")
        doc = JSON.parse(ok("status", "--json", BETA))

        assert_equal [{ "piece" => "P1", "until" => "three closures" }],
                     doc["deferred"]
    end

    # Planned three hours before the clock: named with its age.
    def test_json_names_each_unsent_piece_with_its_age
        ok("piece", BETA, "new", "--title", "Judge the practices", "--route",
           "opus, effort: high")
        stamp_last(Ledger::Write.now - (3 * 3_600_000))
        doc = JSON.parse(ok("status", "--json", BETA))

        assert_equal [{ "piece" => "P1", "minutes" => 180 }], doc["unsent"]
        assert_includes doc["line"], " · ready, unsent: P1 (3 h)"
    end

    def stamp_last(at)
        db[:events].where(id: db[:events].max(:id)).update(at:)
    end

    def test_a_bad_limit_is_refused_naming_the_variable
        ENV["LEDGER_READY_LIMIT"] = "soon"
        Ledger::Ready.instance_variable_set(:@limit, nil)
        assert_refused("status", BETA, "LEDGER_READY_LIMIT=soon")
    ensure
        ENV.delete("LEDGER_READY_LIMIT")
        Ledger::Ready.instance_variable_set(:@limit, nil)
    end

    def test_a_ledger_without_a_live_address_is_refused
        assert_refused("status", "/work/nowhere/LEDGER.md",
                       "no live ledger at /work/nowhere/LEDGER.md")
    end
end
