# frozen_string_literal: true

require_relative "threads_report_case"

# `threads-report`: per mechanism, the events fired and those counted as
# acted on over a window and a ledger; the text, the refusals; nothing
# is written.
class ThreadsReportTest < ThreadsReportCase
    def test_fired_and_acted_on_counts_per_mechanism_over_every_ledger
        asks = mechanism(json("--since", "2026-12-10"), "asks")

        assert_equal [3, 2], asks.values_at("fired", "acted")
        assert_equal({ "answered" => 1, "read-page" => 1, "read-word" => 1 },
                     asks["events"].reject { |_, n| n.zero? })
    end

    def test_the_window_counts_rows_from_its_start_only
        all = mechanism(json, "asks")
        window = mechanism(json("--since", "2026-12-10"), "asks")

        assert_equal [4, 3], [all["fired"], window["fired"]]
    end

    def test_one_ledger_counts_its_own_rows
        alpha = json("L#{@ledger[:id]}")
        beta = json("/work/beta/LEDGER.md")

        assert_equal [1, 1],
                     mechanism(alpha, "triggers").values_at("fired", "acted")
        assert_equal 0, mechanism(alpha, "asks")["fired"]
        assert_equal 0, mechanism(beta, "triggers")["fired"]
    end

    def test_a_mechanism_that_never_fired_is_listed_with_zero
        page = mechanism(json("--since", "2026-12-10"), "page")

        assert_equal [0, 0], page.values_at("fired", "acted")
    end

    def test_the_text_says_not_measured_yet_never_a_guess
        out = report("--since", "2026-12-10")

        assert_match(%r{^polls\s+1\s+-\s+polls/h\s+0\.66\s+not measured yet$},
                     out)
        assert_match(%r{^asks\s+3\s+2\s+repeats/h\s+0\.08\s+not measured yet$},
                     out)
        assert_match(/^triggers\s+1\s+1\s+-\s+-\s+-$/, out)
        assert_includes out, "threads-report since 2026-12-10"
        assert_match(/^asks\.read-page\s+1$/, out)
    end

    def test_with_no_baseline_the_column_says_so_and_the_window_is_printed
        out = with_env(nil) { ok("threads-report", "--since", "2026-12-10") }

        assert_match(%r{^asks\s+3\s+2\s+repeats/h\s+no baseline given\s+not},
                     out)
        assert_match(/^triggers\s+1\s+1\s+-\s+-\s+-$/, out)
    end

    def test_the_environment_names_the_baseline
        out = with_env(@baseline) { ok("threads-report") }

        assert_match(%r{^polls\s+1\s+-\s+polls/h\s+0\.66\s}, out)
    end

    def test_a_baseline_that_is_no_table_is_refused
        File.write(@baseline, "nothing here\n")

        assert_refused("threads-report", "--baseline", @baseline,
                       "no row `all`")
    end

    def test_a_baseline_file_that_is_missing_is_refused
        assert_refused("threads-report", "--baseline",
                       File.join(@dir, "none.txt"), "baseline: ")
    end

    def test_a_bad_date_is_refused
        assert_refused("threads-report", "--since", "10/12/2026",
                       "--since wants YYYY-MM-DD")
        assert_refused("threads-report", "--since", "2026-13-40",
                       "--since wants a real date")
    end

    def test_an_unknown_ledger_is_refused
        assert_refused("threads-report", "/work/none/LEDGER.md", "no live")
    end

    # BLOCK run with LEDGER_THREADS_BASELINE set to VALUE (unset for nil).
    def with_env(value)
        kept = ENV.fetch("LEDGER_THREADS_BASELINE", nil)
        ENV["LEDGER_THREADS_BASELINE"] = value
        yield
    ensure
        ENV["LEDGER_THREADS_BASELINE"] = kept
    end

    def test_it_writes_nothing
        before = [db[:outcomes].count, db[:events].count]
        report("--since", "2026-12-10")

        assert_equal before, [db[:outcomes].count, db[:events].count]
    end
end
