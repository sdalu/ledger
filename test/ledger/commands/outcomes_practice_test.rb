# frozen_string_literal: true

require_relative "helper"
require "ledger/outcomes"

# The `practice` outcomes of `stats` (`stats-read`); `close-summary` is
# in close_test.rb, `status-label` in the heartbeat hook's test.
class OutcomesPracticeTest < CommandCase
    def stats_reads = db[:outcomes].where(rule: "stats-read").order(:id)

    def test_each_stats_run_records_a_stats_read
        ENV["CLAUDE_CODE_SESSION_ID"] = "s4"
        ok("stats")
        ok("stats", "--json")
        ok("stats", BETA)

        assert_equal [["practice", nil, "s4", "2 ledgers, 0 routes"],
                      ["practice", nil, "s4", "2 ledgers, 0 routes"],
                      ["practice", @beta, "s4", "1 ledgers, 0 routes"]],
                     stats_reads.select_map(%i[kind ledger_id session detail])
    ensure
        ENV.delete("CLAUDE_CODE_SESSION_ID")
    end

    def test_a_refused_stats_records_no_stats_read
        assert_equal 2, cli("stats", "/work/none/LEDGER.md")[0]

        assert_empty stats_reads.all
    end

    def test_stats_still_answers_when_its_row_cannot_be_written
        db.run("CREATE TRIGGER no_rows BEFORE INSERT ON outcomes " \
               "BEGIN SELECT RAISE(ABORT, 'locked'); END")
        code, _out, err = cli("stats")

        assert_equal 0, code
        assert_match(/ledger: outcome not recorded: .*locked/, err)
    end
end
