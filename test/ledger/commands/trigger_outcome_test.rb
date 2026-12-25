# frozen_string_literal: true

require_relative "trigger_case"

# What arming a trigger records and costs: the `triggers.armed` row, once
# for one text, none for a dry run, and no wait on a lock.
class TriggerOutcomeTest < TriggerCase
    def arm(spec) = ok("piece", BETA, "P1", "--trigger", spec)

    def test_arming_is_an_outcome_row_once_for_one_text
        arm("commit")
        arm("commit")
        arm("peer 4f2a")

        armed = threads_rows.select { it[0] == "triggers.armed" }
        texts = armed.map { [it[1], it[2][/\A[^,]+/]] }
        assert_equal [%w[P1 commit], ["P1", "peer 4f2a"]], texts
        assert_match(/, armed \d{4}-\d\d-\d\dT/, armed.first[2])
    end

    def test_arming_and_reading_it_never_wait_on_a_lock
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        arm("commit")
        ok("status", BETA)

        assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) -
                        started, :<, 1
        assert_includes threads_rows.map(&:first), "triggers.armed"
    end

    def test_a_dry_run_arms_nothing
        ok("piece", BETA, "P1", "--trigger", "commit", "--dry-run")

        assert_nil tree_row("P", row_id(:pieces, 1))&.fetch(:trigger)
        assert_empty threads_rows
    end
end
