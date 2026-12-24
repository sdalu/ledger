# frozen_string_literal: true

require "json"

require_relative "helper"

# The ledger BETA with a piece, and what the `user-ask` tests read of it:
# the asks' rows and the `threads` outcome rows of the asks mechanism.
class UserAskCase < CommandCase
    def setup
        super
        ok("piece", BETA, "new", "--title", "Ship the parser", "--route",
           "haiku, effort: low", "--problem", "it waits", "--risk",
           "4/10 — a bad push")
    end

    # An ask filed with the quote the tests share.
    def file(title = "Close the workplace ledger", *)
        ok("user-ask", BETA, title, "--quote", "close it and tell me", *)
    end

    def asks = db[:asks].order(:n).all

    # One column of the asks, in order.
    def column(name) = asks.map { it[name] }

    def threads_rows
        db[:outcomes].where(kind: "threads").order(:id)
                     .select_map(%i[rule ref detail])
    end
end
