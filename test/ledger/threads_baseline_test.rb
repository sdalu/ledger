# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)

require "ledger/threads_baseline"

# The baseline table's format, on a synthetic copy: the row `all` read
# by the names of the header's columns.
class ThreadsBaselineTest < Minitest::Test
    TABLE = <<~TEXT
        sessions          n   msgs   hours     poll/h (n)   code/h (n)  stale/h (n)  wrong/h (n)rootlost/h (n) repeat/h (n)
        <30 msgs         10    100   10.0      0.50 (5)     0.10 (1)     0.00 (0)     0.00 (0)     0.00 (0)     0.00 (0)
        >100 msgs         5    400   40.0      0.70 (28)    0.00 (0)     0.00 (0)     0.00 (0)     0.00 (0)     0.00 (0)
        all              15    500   50.0      0.66 (33)    0.02 (1)     0.04 (2)     0.06 (3)     0.00 (0)     0.08 (4)
    TEXT

    def setup = @dir = Dir.mktmpdir("ledger-baseline-test")
    def teardown = FileUtils.rm_rf(@dir)

    def file(text)
        File.join(@dir, "baseline.txt").tap { File.write(it, text) }
    end

    def test_the_row_all_is_read_by_column_name
        base = Ledger::ThreadsBaseline.read(file(TABLE))

        rates = %w[poll code stale wrong rootlost repeat]
                .map { base.rate(it) }
        assert_equal [0.66, 0.02, 0.04, 0.06, 0.0, 0.08], rates
        assert_equal [15, 50.0], [base.sessions, base.hours]
    end

    def test_a_column_the_file_lacks_has_no_rate
        assert_nil Ledger::ThreadsBaseline.read(file(TABLE)).rate("nothing")
    end

    def test_a_file_with_no_row_all_is_refused
        assert_raises(Ledger::ThreadsBaseline::Unreadable) do
            Ledger::ThreadsBaseline.read(file(TABLE.lines.first(2).join))
        end
    end

    def test_a_file_with_no_header_is_refused
        assert_raises(Ledger::ThreadsBaseline::Unreadable) do
            Ledger::ThreadsBaseline.read(file(TABLE.lines.last))
        end
    end
end
