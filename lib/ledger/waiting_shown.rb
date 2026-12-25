# frozen_string_literal: true

require "ledger/outcomes"
require "ledger/threads_events"

module Ledger
    # The `replies.waiting-lines-shown` row (docs/journal.md, section 1):
    # the status line of a ledger names what waits on the user (the
    # clauses `waiting on you`, `being prepared`, `your word`), written
    # when `status`, `check`, `survey` or the Stop status line shows it,
    # once per change of what they name for the session and ledger (the
    # last row's detail is the clauses as shown; a line naming nothing
    # writes none).
    module WaitingShown
        module_function

        # TEXT is Derive::StatusLine#waiting_text; PATH the journal of
        # the command or hook that shows the line; -> whether it wrote.
        def call(ledger_id, text, path:, session: Outcomes.session)
            return false if text.empty?

            ThreadsEvents.record(mechanism: "replies",
                                 event: "waiting-lines-shown", ledger_id:,
                                 session:, detail: text, changed: true, path:,
                                 err: nil)
        end
    end
end
