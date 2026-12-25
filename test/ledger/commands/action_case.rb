# frozen_string_literal: true

require_relative "merge_case"

# The ledger BETA as the tests of `--take` on a tree action share it
# (MergeCase's: P1 the target, P2 with P3 under it, U1 under P2, O1, O2,
# and a noticed line Z1 under P2), and the viewer's entry N1 of an
# action.
class ActionCase < MergeCase
    ROUTE_ARGS = ["--route", "haiku, effort: low"].freeze

    def setup
        super
        ok("noticed", BETA, "a passing remark", "--parent", "P2")
    end

    # The id of the entry the viewer sent for ACTION on ITEM.
    def send_action(action, item, text = "", **fields)
        entry = { "action" => action, "item" => item, "text" => text,
                  **fields.transform_keys(&:to_s) }
        Ledger::Inbox.append(@journal, BETA, [entry],
                             actor: "viewer:anna").first
    end

    def taken = db[:inbox_entries].where(ledger_id: @beta).select_map(:taken_id)

    def assert_filed(out, id = "N1")
        assert_includes out, "taken: #{id}; pending: none"
        refute_nil taken.last
    end
end
