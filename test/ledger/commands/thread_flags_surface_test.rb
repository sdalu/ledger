# frozen_string_literal: true

require_relative "thread_flags_case"

# What the thread rules say where a session reads: `check`, `status`,
# `show` and the JSON, and the `threads.flagged` rows a command records.
class ThreadFlagsSurfaceTest < ThreadFlagsCase
    def setup
        super
        ok("noticed", BETA, "the old header wraps")
        age("Z", 1, Ledger::Write.now - (15 * DAY))
    end

    def flagged_rows
        db[:outcomes].where(rule: "threads.flagged")
                     .select_map(%i[ref detail])
    end

    def test_check_warns_and_still_passes
        code, out, = cli("check", BETA)

        assert_equal 0, code
        assert_includes out, "warn unopened-untouched -- Z1: unopened and " \
                             "untouched: drop it, or open it"
        assert_includes out, "ok   side-goals"
    end

    def test_check_final_does_not_fail_on_a_flag
        derive = Ledger::Derive.read(db, snapshot)
        report = Ledger::Checks.run(snapshot, final: true, derive:)
                               .find { it[0] == "unopened-untouched" }

        assert_equal true, report[1]
        assert_includes report[2], "Z1"
    end

    def test_a_flag_never_fails_the_write_path
        failures = Ledger::Checks.call(snapshot).map(&:first)

        refute_includes failures, "unopened-untouched"
    end

    def test_check_json_carries_the_rule_as_ok
        doc = JSON.parse(ok("check", "--json", BETA))
        report = doc["reports"].find { it["name"] == "unopened-untouched" }

        assert_equal true, report["ok"]
        assert_match(/\AZ1: /, report["detail"])
    end

    def test_check_fix_hints_name_each_rule
        Ledger::ThreadFlags::RULES.each do |rule|
            assert Ledger::Checks::HINTS.key?(rule), rule
        end
    end

    def test_the_status_line_names_the_flagged_items
        assert_includes ok("status", BETA), " · 1 flagged: Z1"
    end

    def test_the_status_line_says_nothing_when_nothing_is_flagged
        age("Z", 1, Ledger::Write.now)

        refute_includes ok("status", BETA), "flagged"
    end

    def test_show_an_item_says_what_flags_it
        out = ok("show", BETA, "Z1")

        assert_includes out, "flagged: unopened-untouched, unopened and " \
                             "untouched: drop it, or open it"
    end

    def test_show_an_item_with_no_flag_says_none
        refute_includes ok("show", BETA, "G1"), "flagged"
    end

    def test_show_the_ledger_ends_with_the_flagged_items
        assert_match(/^flagged: Z1 unopened-untouched\n\z/, ok("show", BETA))
    end

    def test_the_json_tree_row_carries_its_flags
        row = JSON.parse(ok("show", BETA, "--json"))["tree"]
                  .find { it["id"] == "Z1" }

        assert_equal(["unopened-untouched"], row["flags"].map { it["rule"] })
        assert_equal [], JSON.parse(ok("show", BETA, "--json"))["tree"]
                             .find { it["id"] == "G1" }["flags"]
    end

    def test_a_command_records_each_flag_once_for_a_day
        ok("status", BETA)
        ok("check", BETA)
        ok("status", BETA)

        day = Time.now.strftime("%F")
        assert_equal [[nil, "ref Z1; unopened-untouched #{day}"]],
                     flagged_rows
    end

    def test_a_flag_on_a_piece_is_recorded_under_its_code
        piece_new("a plan nobody started")
        age("P", row_id(:pieces, 1), Ledger::Write.now - (15 * DAY))
        ok("status", BETA)

        day = Time.now.strftime("%F")
        assert_includes flagged_rows, ["P1", "unopened-untouched #{day}"]
    end

    def test_the_next_day_records_it_again
        ok("status", BETA)
        derive = Ledger::Derive.read(db, snapshot)
        tomorrow = Ledger::Write.now + DAY
        written = Ledger::ThreadFlags.record(
            @journal, derive.flags, ledger_id: @beta, now: tomorrow, err: nil
        )

        assert_equal 1, written
        assert_equal 2, flagged_rows.size
    end

    def test_a_dry_run_records_nothing
        ok("noticed", BETA, "another line", "--dry-run")

        assert_empty flagged_rows
    end
end
