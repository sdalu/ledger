# frozen_string_literal: true

require_relative "trigger_case"

# What happens to a trigger after it fires: picked, folded, the status
# line, the JSON and the outcome rows the first command that reads each
# stage writes.
class TriggerLifeTest < TriggerCase
    def test_leaving_parked_after_the_fire_is_picking_it
        park("commit")
        commit(row_id(:pieces, 2))
        ok("piece", BETA, "P1", "--status", "planned")

        assert_equal :picked, state
        refute_nil entry.picked_at
    end

    def test_a_piece_not_parked_when_it_happens_has_nothing_to_take_up
        park("commit")
        ok("piece", BETA, "P1", "--status", "planned")
        commit(row_id(:pieces, 2))

        assert_equal :armed, state
        assert_nil entry.fired_at
    end

    def test_a_fired_trigger_nobody_picks_folds_after_a_day
        park("commit")
        commit(row_id(:pieces, 2))
        at = entry.fired_at

        assert_equal :fired, state(now: at + DAY - 1)
        assert_equal :folded, state(now: at + DAY)
    end

    def test_the_status_line_lists_the_fired_ones_until_picked
        park("commit")

        refute_match(/triggers? fired/, ok("status", BETA))
        commit(row_id(:pieces, 2))

        assert_includes ok("status", BETA), " · 1 trigger fired: P1"
        ok("piece", BETA, "P1", "--status", "planned")

        refute_match(/triggers? fired/, ok("status", BETA))
    end

    def test_two_fired_say_so_in_the_plural
        park("commit")
        ok("piece", BETA, "P2", *PARKED, "--trigger", "commit")
        commit(row_id(:pieces, 2))

        assert_includes ok("status", BETA), "2 triggers fired: P1, P2"
    end

    def test_json_carries_fired
        park("commit")
        commit(row_id(:pieces, 2))
        tree = document["tree"].find { it["id"] == "P1" }["trigger"]

        assert_equal "fired", tree["state"]
        refute_nil tree["fired_at"]
    end

    def test_show_json_carries_fired
        park("commit")
        commit(row_id(:pieces, 2))
        item = JSON.parse(ok("show", BETA, "P1", "--json"))["item"]

        assert_equal "fired", item.dig("tree", "trigger", "state")
    end

    def test_show_carries_fired
        park("commit")
        commit(row_id(:pieces, 2))

        assert_match(/^trigger: commit \(fired \d{4}-/, ok("show", BETA, "P1"))
    end

    def test_the_first_command_that_reads_it_fired_records_it_once
        park("commit")

        assert_equal ["triggers.armed"], rules
        commit(row_id(:pieces, 2))
        2.times { ok("status", BETA) }

        assert_equal %w[triggers.armed triggers.fired], rules
        assert_equal "P1", threads_rows.last[1]
    end

    def test_picked_is_recorded_after_fired
        park("commit")
        commit(row_id(:pieces, 2))
        ok("status", BETA)
        ok("piece", BETA, "P1", "--status", "planned")

        assert_equal %w[triggers.armed triggers.fired triggers.picked], rules
    end

    def test_a_pick_never_seen_fired_records_both_rows
        park("commit")
        commit(row_id(:pieces, 2))
        write do |change|
            change.update(:pieces, row_id(:pieces, 1), status: "planned",
                                                       until: nil)
        end
        ok("status", BETA)

        assert_equal %w[triggers.armed triggers.fired triggers.picked], rules
    end

    def test_folded_is_recorded_by_the_first_read_after_the_day
        park("commit")
        commit(row_id(:pieces, 2))
        ok("status", BETA)
        Ledger::Triggers.record(db, Ledger::Triggers.read(
                                        db, snapshot,
                                        now: entry.fired_at + DAY
                                    ), ledger_id: @beta, path: @journal.path)

        assert_equal %w[triggers.armed triggers.fired triggers.folded], rules
    end

    def test_a_dry_run_records_nothing
        park("commit")
        commit(row_id(:pieces, 2))
        ok("noticed", BETA, "a line", "--dry-run")

        assert_equal ["triggers.armed"], rules
    end
end
