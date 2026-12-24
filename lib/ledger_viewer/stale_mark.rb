# frozen_string_literal: true

require "ledger/freshness"

module LedgerViewer
    # The stale mark of a ledger's document: the time its ledger has stood
    # stale since (ISO 8601), or nil. The viewer has no session, so any
    # session linked to the ledger showing the activity makes it stale
    # (Ledger::Freshness).
    module StaleMark
        module_function

        # DOCUMENT (a ledger's JSON v1 document) with its `stale_since`
        # set, for the ledger ENTRY names in JOURNAL.
        def mark(document, journal, entry)
            since = Ledger::Freshness.stale_since(journal.db, entry.ledger_id,
                                                  journal: journal.path)
            document.tap { it["ledger"]["stale_since"] = since }
        end
    end
end
