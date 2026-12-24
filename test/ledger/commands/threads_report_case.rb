# frozen_string_literal: true

require "json"

require_relative "helper"

# `threads-report` tests: rows of kind `threads` on two ledgers, one
# before the window, a baseline file of the format the design's baseline
# has, and the command's JSON read back.
class ThreadsReportCase < CommandCase
    DAY = 86_400_000
    # 2026-12-10, local midnight, as `--since 2026-12-10` reads it.
    SINCE = (Time.new(2026, 12, 10).to_r * 1000).to_i
    BASELINE = <<~TEXT
        sessions          n   msgs   hours     poll/h (n)   code/h (n)  stale/h (n)  wrong/h (n)rootlost/h (n) repeat/h (n)
        all              15    500   50.0      0.66 (33)    0.02 (1)     0.04 (2)     0.06 (3)     0.00 (0)     0.08 (4)
    TEXT
    # [rule, ledger (:beta or :alpha), at, session]
    ROWS = [["asks.answered", :beta, SINCE + 1, nil],
            ["asks.read-page", :beta, SINCE + 2, "s1"],
            ["asks.read-word", :beta, SINCE + 3, "s1"],
            ["polls.remains-typed", :beta, SINCE + 4, "s1"],
            ["triggers.picked", :alpha, SINCE + 5, nil],
            ["asks.read-page", :beta, SINCE - DAY, nil]].freeze

    def setup
        super
        @baseline = File.join(@dir, "baseline.txt")
        File.write(@baseline, BASELINE)
        ROWS.each { |rule, ledger, at, session| row(rule, ledger, at, session) }
        # another kind, never counted
        db[:outcomes].insert(at: SINCE + 6, kind: "practice",
                             rule: "asks.read-page")
    end

    def row(rule, ledger, at, session)
        id = ledger == :beta ? @beta : @ledger[:id]
        db[:outcomes].insert(ledger_id: id, at:, kind: "threads", rule:,
                             session:)
    end

    def report(*) = ok("threads-report", *, "--baseline", @baseline)
    def json(*) = JSON.parse(report(*, "--json"))

    def mechanism(json, name)
        json["mechanisms"].find { it["mechanism"] == name }
    end
end
