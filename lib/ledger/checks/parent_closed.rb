# frozen_string_literal: true

require "ledger/relations"

module Ledger
    module Checks
        # parent-closed: a live ledger whose parent ledger has closed since
        # (Relations). A warning rule that announces one note and has no
        # problems, so that neither a plain check, `--final` nor the write
        # path ever fails on it: it asks the user to follow the parent, move
        # this ledger or close it, which a finish does not wait for.
        class ParentClosed
            RULE = "parent-closed"
            HINTS = {
                RULE =>
                    "the ledger this one is a subproject of has closed: " \
                    "close this one too, or put it under another with " \
                    "`bin/ledger under PATH LEDGER[:G<n>]` (`none` for " \
                    "no parent); a warning only"
            }.freeze

            def problems(_derive) = []
            def final(_derive) = []
            def compared(_derive) = []

            # One line naming the closed parent; none for a closed ledger
            # or a parent that is live.
            def notes(derive)
                parent = derive.relations.parent
                return [] unless parent&.closed
                return [] if derive.snapshot.ledger[:closed_at]

                ["#{Relations.describe(parent)}: close this ledger or " \
                 "move it (under)"]
            end
        end
    end
end
