# frozen_string_literal: true

require "json"

require_relative "helper"

# BETA with two live ledgers beside it, GAMMA and DELTA: what the tests of
# `under` and `new --under` share.
class UnderCase < CommandCase
    GAMMA = "/work/gamma/LEDGER.md"
    DELTA = "/work/delta/LEDGER.md"

    def setup
        super
        ok("new", GAMMA, *GOAL)
        ok("new", DELTA, *GOAL)
        @gamma = db[:ledgers].where(place: "/work/gamma").get(:id)
        @delta = db[:ledgers].where(place: "/work/delta").get(:id)
    end

    # [kind, other id, goal row] of the relations ledger ID set.
    def relations(id = @beta)
        db[:ledger_relations].where(ledger_id: id).order(:id)
                             .select_map(%i[kind other_id goal_id])
    end

    def goal_row(id, number)
        db[:goals].where(ledger_id: id, n: number).get(:id)
    end

    def close_ledger(address)
        ok("criterion", address, "D1", "--met", "seen")
        ok("close", address)
    end

    # The header object of `show --json` of the ledger at ADDRESS.
    def header(address) = JSON.parse(ok("show", address, "--json"))["ledger"]
end
