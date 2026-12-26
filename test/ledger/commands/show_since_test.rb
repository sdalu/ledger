# frozen_string_literal: true

require "json"

require_relative "helper"

# `show PATH --json --since WHEN`: the export with `moved_since`, WHEN a
# time or `seen`, the last mark of the viewer.
class ShowSinceTest < CommandCase
    def test_the_export_has_no_moved_since_without_a_time
        refute JSON.parse(ok("show", BETA, "--json")).key?("moved_since")
    end

    def test_a_time_adds_what_moved_after_it
        ok("criterion", BETA, "new", "--text", "docs match")
        found = moved("2000-01-01")

        assert_equal %w[for_you moved since], found.keys.sort
        entry = found["moved"].find { it["code"] == "D2" }

        assert_equal ["added", "docs match"], entry.values_at("change", "title")
        assert_match(/\A2000-01-01T00:00:00[+-]\d\d:\d\d\z/, found["since"])
    end

    def test_a_time_after_the_writes_leaves_nothing
        ok("criterion", BETA, "new", "--text", "docs match")
        found = moved("2999-01-01 10:00")

        assert_equal [[], []], found.values_at("for_you", "moved")
    end

    def test_seen_takes_the_last_mark_of_the_viewer
        ok("criterion", BETA, "new", "--text", "first")
        mark(Ledger::Write.now)
        sleep 0.01
        ok("criterion", BETA, "new", "--text", "second")
        found = moved("seen")

        assert_equal(["D3"], found["moved"].map { it["code"] })
    end

    def test_seen_with_no_mark_is_refused
        assert_refused("show", BETA, "--json", "--since", "seen",
                       "the ledger was never marked seen")
    end

    def test_a_time_that_is_no_time_is_refused
        assert_refused("show", BETA, "--json", "--since", "12/25/2026",
                       "--since takes")
    end

    def test_since_is_for_the_whole_ledgers_json
        assert_refused("show", BETA, "--since", "2000-01-01",
                       "--since is for the whole ledger's JSON")
        assert_refused("show", BETA, "D1", "--json", "--since", "2000-01-01",
                       "--since is for the whole ledger's JSON")
    end

    def test_the_header_names_the_last_mark
        assert_nil header["seen_at"]
        mark(Ledger::Write.now)

        assert_match(/\A\d{4}-\d\d-\d\dT/, header["seen_at"])
    end

    def test_the_index_names_the_last_mark_of_each_ledger
        write("import") { piece(it) }
        mark(Ledger::Write.now)
        seen = Ledger::Read.index(@journal)[:ledgers].to_h do |entry|
            [entry[:id], entry[:seen_at]]
        end

        assert_equal [@beta], seen.compact.keys
        assert_includes seen, @ledger[:id]
    end

    private

    def moved(word)
        JSON.parse(ok("show", BETA, "--json", "--since", word))["moved_since"]
    end

    def header = JSON.parse(ok("show", BETA, "--json"))["ledger"]

    def mark(at)
        Ledger::Outcomes.write([{ kind: "threads", rule: "page.ledger-seen",
                                  ledger_id: @beta, session: "viewer:ann",
                                  at: }], path: @journal.path)
    end
end
