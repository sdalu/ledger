# frozen_string_literal: true

require "ledger/derive"
require "ledger/viewer_state"
require "ledger/waiting_shown"

module Ledger
    # The status line a session reads (`status`, `check`): the line of
    # DERIVE ending with `viewer down` while the viewer does not answer
    # (ViewerState), and the `replies.waiting-lines-shown` row of what it
    # names that waits (WaitingShown).
    module ShownLine
        module_function

        # -> the line as text, MARK being the ledger's Freshness stamp.
        def call(journal, snapshot, derive, mark)
            down = ViewerState.shown?(journal, snapshot)
            line = Derive::StatusLine.new(derive, freshness: mark,
                                                  viewer_down: down)
            WaitingShown.call(snapshot.ledger_id, line.waiting_text,
                              path: journal.path)
            line.to_s
        end
    end
end
