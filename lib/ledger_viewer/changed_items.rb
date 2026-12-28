# frozen_string_literal: true

require "json"

require "ledger/event_rows"
require "ledger/moved_phrase"

module LedgerViewer
    # The item codes (P4, O2, ...) the events of a ledger touched in a
    # range of its event ids, read from the rows those events wrote.
    # A row of a table that is no item's, or that hangs off an owner the
    # journal no longer holds, names nothing.
    module ChangedItems
        COLUMNS = [Sequel[:event_rows][:tbl], Sequel[:event_rows][:before],
                   Sequel[:event_rows][:after]].freeze
        ITEMS = Ledger::MovedPhrase::ITEMS
        OWNED = Ledger::MovedPhrase::OWNED
        OWNERS = Ledger::MovedPhrase::OWNER_TABLES

        module_function

        # The codes, ordered, of LEDGER_ID's events with an id after FROM
        # and up to TO.
        def of(db, ledger_id, from, to)
            return [] unless to > from

            set = Ledger::EventRows.of(db, ledger_id).select(*COLUMNS)
            events = Sequel[:events][:id]
            rows = set.where((events > from) & (events <= to)).all
            owned = []
            codes = rows.filter_map { direct(it, owned) }
            (codes + numbered(db, owned)).uniq.sort_by { order(it) }
        end

        # The code of a row of an item table; a row of a table that hangs
        # off a piece or a question is put in OWNED as [table, owner id].
        def direct(row, owned)
            table = row[:tbl]
            body = JSON.parse(row[:after] || row[:before])
            letter = ITEMS[table]
            return "#{letter}#{body[table == "noticed" ? "id" : "n"]}" if letter

            column = OWNED[table]&.first or return
            owned << [OWNERS.fetch(column), body[column.to_s]]
            nil
        end

        # The codes of the owners [table, id] of rows.
        def numbered(db, owned)
            owned.uniq.group_by(&:first).flat_map do |table, pairs|
                letter = table == "pieces" ? "P" : "O"
                numbers = db[table.to_sym].where(id: pairs.map(&:last))
                                          .select_map(:n)
                numbers.map { "#{letter}#{it}" }
            end
        end

        def order(code) = [code[0], code[1..].to_i]
    end
end
