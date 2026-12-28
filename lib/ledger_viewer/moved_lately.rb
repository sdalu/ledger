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

        # {ledger id => [the time of its last mark, the id of its newest
        # outcome row of the two kinds the reading depends on]} for the
        # ledgers marked, in one statement for them all: a mark is an
        # outcome, no event, and a fired trigger is another, so neither
        # moves a ledger's version. A key of the reading, with it.
        def marks(db)
            seen = Sequel.case({ Ledger::LedgerSeen::RULE => Sequel[:at] },
                               nil, Sequel[:rule])
            kinds = [Ledger::LedgerSeen::RULE, Ledger::MovedSince::FIRED]
            rows = db[:outcomes].where(kind: "threads", rule: kinds)
                                .exclude(ledger_id: nil).group(:ledger_id)
            rows.select(:ledger_id, Sequel.function(:max, seen).as(:seen),
                        Sequel.function(:max, :id).as(:last))
                .to_h { [it[:ledger_id], it.values_at(:seen, :last)] }
        end

        # The Moved of the ledger row LEDGER_ID in DB, SINCE being the
        # time of its mark (marks); nil for a ledger that was never
        # marked seen, of which nothing can be said.
        def read(db, ledger_id, since)
            return unless since

            snapshot = Ledger::Snapshot.read(db, ledger_id)
            found = Ledger::MovedSince.read(db, snapshot, since)
            Moved.new(since: Time.at(since / 1000.0), **found)
        end
    end
end
