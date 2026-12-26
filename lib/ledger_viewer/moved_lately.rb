# frozen_string_literal: true

require "ledger/ledger_seen"
require "ledger/moved_since"
require "ledger/snapshot"

module LedgerViewer
    # What moved in a live ledger since the user last marked it seen
    # (Ledger::LedgerSeen), read from the journal's events and its trigger
    # outcomes (Ledger::MovedSince), never from a row's `touched_at`.
    # `for_you` holds what asks something of the user and still does, `moved`
    # the rest; each entry is `{code:, title:, change:, at:}` (`at` in ms).
    module MovedLately
        # `since` is the time of the mark, a Time.
        Moved = Data.define(:since, :for_you, :moved) do
            def count = for_you.length + moved.length
        end

        module_function

        # The Moved of the ledger row LEDGER_ID in DB; nil for a ledger
        # that was never marked seen, of which nothing can be said.
        def read(db, ledger_id)
            since = Ledger::LedgerSeen.at(db, ledger_id) or return

            snapshot = Ledger::Snapshot.read(db, ledger_id)
            found = Ledger::MovedSince.read(db, snapshot, since)
            Moved.new(since: Time.at(since / 1000.0), **found)
        end
    end
end
