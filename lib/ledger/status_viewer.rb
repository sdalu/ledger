# frozen_string_literal: true

require "ledger/grant"

module Ledger
    # The clauses of the status line (Derive::StatusLine) for what the
    # user's side holds: the viewer's entries not filed, and the standing
    # grant (Grant) while it holds. Mixed into StatusLine, whose `clause`
    # it uses.
    module StatusViewer
        private

        # Every entry has an N<n>, a malformed one too, so each pending
        # one is named.
        def viewer
            ids = @derive.pending_entries.map { "N#{it[:n]}" }
            [clause("from the viewer", ids),
             *Grant.clause(@derive.snapshot)].compact
        end
    end
end
