# frozen_string_literal: true

require "ledger/hooks/grant_gate"

module Ledger
    module Hooks
        # A merge the user's words let through (another piece holds an
        # unspent commit or merge word, or nothing refuses it) under a
        # standing grant (GrantGate) that covers it. The words decide the
        # merge; the grant only releases the pieces of its commits that
        # still await merge, which no word was given on, so a use naming
        # them is left for the record hook (GrantPending, GrantRecord)
        # once the merge has landed. A merge that names no such piece, or
        # that the grant does not cover, leaves nothing.
        module GrantMerge
            module_function

            # Adds to USES the use of the grant of FOUND for CALL, naming
            # the pieces that await merge; -> nil.
            def note(found, call, dir, uses)
                return unless call.action == "merge"

                verdict = GrantGate.decide(found, call, dir)
                return unless verdict.is_a?(GrantGate::Use)

                pieces = verdict.pieces.select { awaited?(verdict.ledger, it) }
                uses << verdict.with(pieces:) unless pieces.empty?
                nil
            end

            # Whether the piece CODE (P<n>) of LEDGER awaits merge.
            def awaited?(ledger, code)
                piece = ledger.derive.pieces.find { "P#{it[:n]}" == code }
                piece && ledger.derive.awaits(piece).assoc("merge")
            end
        end
    end
end
