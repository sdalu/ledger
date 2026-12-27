# frozen_string_literal: true

require_relative "clock"

module LedgerViewer
    module Render
        # The ledger's Close and Abandon, as the Record tab and the head of
        # a ledger page offer them.
        class WordForm
            CLOSE = "The session closes it with ledger close: it leaves " \
                    "the list of live ledgers, its history stays in the " \
                    "journal, and its noticed lines are offered to carry. " \
                    "Nothing closes if the ledger changed meanwhile."
            ABANDON = "The session closes it unfinished with ledger close " \
                      "--abandon: the pieces not finished are dropped, the " \
                      "open questions closed, and it leaves the list of " \
                      "live ledgers. Its history stays in the journal."

            def initialize(scope, lid, token)
                @scope = scope
                @lid = lid
                @token = token
            end

            # The ledger's Close when its status proposes it, or the
            # close asked and not filed yet; nothing otherwise.
            def close(reading)
                asked = reading.unfiled_on("close").first
                if asked
                    return @scope.partial("ledger/flight_close",
                                          id: asked["id"],
                                          receipt: Clock.receipt(asked))
                end
                return "" unless reading.ready_to_close?
                return "" if reading.unfiled_on("abandon").any?

                @scope.partial("ledger/close",
                               { lid: @lid, token: @token, says: CLOSE })
            end

            # The ledger's Abandon, on any live ledger, or the abandon
            # asked and not filed yet; nothing once a close is asked, which
            # the abandon would contradict.
            def abandon(reading)
                asked = reading.unfiled_on("abandon").first
                if asked
                    return @scope.partial("ledger/flight_abandon",
                                          id: asked["id"],
                                          receipt: Clock.receipt(asked))
                end
                return "" if reading.unfiled_on("close").any?

                @scope.partial("ledger/abandon",
                               { lid: @lid, token: @token, says: ABANDON })
            end
        end
    end
end
