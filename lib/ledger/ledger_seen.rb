# frozen_string_literal: true

module Ledger
    # When the user last marked a ledger seen from the viewer: the newest
    # `outcomes` row of kind `threads`, rule `page.ledger-seen`, of the
    # ledger (docs/journal.md, section 1). The mark is an outcome row, never
    # a ledger item, so it moves no ledger's `updated_at`, is no event to
    # undo, and costs the ledger's rows nothing; the row's `session` is the
    # viewer's actor and its `at` the time of the mark.
    #
    #     Ledger::LedgerSeen.at(db, 3)    # => ms, or nil when never marked
    #     Ledger::LedgerSeen.all(db)      # => {3 => ms, ...}
    module LedgerSeen
        RULE = "page.ledger-seen"

        module_function

        # The time (ms) of LEDGER_ID's last mark; nil for none.
        def at(db, ledger_id) = rows(db).where(ledger_id:).max(:at)

        # {ledger id => the time of its last mark} for the ledgers marked.
        def all(db)
            rows(db).exclude(ledger_id: nil).group(:ledger_id)
                    .select_hash(:ledger_id,
                                 Sequel.function(:max, :at).as(:at))
        end

        def rows(db) = db[:outcomes].where(kind: "threads", rule: RULE)
    end
end
