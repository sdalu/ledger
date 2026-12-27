# frozen_string_literal: true

module LedgerViewer
    module Render
        # What the ledger page reads of the standing grant (Ledger::Grant):
        # the grant that holds, and whether the Revoke of it was sent.
        # Mixed into Reading.
        module Granting
            # The grant that holds, `{"actions" => [...], "until" => DAY or
            # nil}`; nil for none.
            def grant = @data["grant"]

            # Whether a Revoke of it was sent and no session took it.
            def revoke_sent?
                inbox.any? { it["action"] == "revoke" && !it["taken"] }
            end
        end
    end
end
