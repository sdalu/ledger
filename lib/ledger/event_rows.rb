# frozen_string_literal: true

module Ledger
    # The writes of one ledger, as the rows of event_rows its events
    # carry, in event order. Every reader of a ledger's history asks
    # through here, so that none of them reads the other ledgers' rows.
    module EventRows
        # What keeps SQLite from the (tbl, row_id) index: the plain `tbl`
        # test picks it, and the journal then reads every ledger's rows of
        # those tables (a diff's snapshots are tens of megabytes) before
        # dropping the other ledgers'. The unary plus leaves the ledger's
        # own events to lead.
        TABLE = Sequel.lit("+event_rows.tbl")

        module_function

        # LEDGER_ID's rows, oldest event first; only those of TABLES (names)
        # when given.
        def of(db, ledger_id, tables = nil)
            set = db[:event_rows].join(:events, id: :event_id)
                                 .where(Sequel[:events][:ledger_id] =>
                                            ledger_id)
                                 .order(Sequel[:events][:id],
                                        Sequel[:event_rows][:rowid])
            tables ? only(set, tables) : set
        end

        # SET (of) cut down to TABLES, a name or a list of names.
        def only(set, tables) = set.where(TABLE => tables)
    end
end
