# frozen_string_literal: true

require_relative "helper"

# `code-false-positive`: the titled-codes hook's wrong refusal, recorded
# as a `replies` event of the ledger; no ledger row is written.
class CodeFalsePositiveTest < CommandCase
    def rows(*columns)
        db[:outcomes].where(rule: "replies.code-false-positive").all
                     .map { |row| row.values_at(*columns) }
    end

    def test_the_mark_is_recorded_with_its_reason
        events = db[:events].count
        ok("code-false-positive", BETA, "P7", "a quoted id, not an item")

        assert_equal [["threads", "P7", "a quoted id, not an item", @beta]],
                     rows(:kind, :ref, :detail, :ledger_id)
        assert_equal events, db[:events].count
    end

    def test_the_reason_is_optional_and_a_code_that_is_no_ref_is_kept
        ok("code-false-positive", BETA, "D3")

        assert_equal [[nil, "ref D3"]], rows(:ref, :detail)
    end

    def test_a_missing_ledger_is_refused
        assert_refused("code-false-positive", "/work/none/LEDGER.md", "P1",
                       "no live ledger")
    end
end
