# frozen_string_literal: true

require "ledger/snapshot"

require_relative "render/threads_tree"

module LedgerViewer
    # What the threads page reads from the journal beyond the ledger's
    # document: the ids of its noticed lines, when each item was first
    # and last written (its events), and the item the session wrote
    # last, the page's you-are-here. A write from the viewer is not the
    # session's.
    module ThreadsFacts
        TABLES = { "goals" => "G", "pieces" => "P", "questions" => "O",
                   "noticed" => "Z" }.freeze

        module_function

        # The Render::ThreadsTree::Facts of the ledger `ledger_id` in `db`.
        def read(db, ledger_id)
            snapshot = Ledger::Snapshot.read(db, ledger_id,
                                             only: TABLES.keys.map(&:to_sym))
            ids = ids(snapshot)
            rows = rows(db, ledger_id).select { ids.key?(key(it)) }
            Render::ThreadsTree::Facts.new(
                noticed: noticed(snapshot), times: times(rows, ids),
                here: here(rows, ids)
            )
        end

        # {[table, row id] => the item's id (P3)} of the ledger.
        def ids(snapshot)
            TABLES.each_with_object({}) do |(table, kind), out|
                snapshot[table.to_sym].each do |row|
                    out[[table, row[:id]]] = "#{kind}#{row[:n] || row[:id]}"
                end
            end
        end

        # The event rows that wrote an item of the ledger, oldest first:
        # tbl, row_id, at, actor.
        def rows(db, ledger_id)
            db[:event_rows].join(:events, id: :event_id)
                           .where(Sequel[:events][:ledger_id] => ledger_id,
                                  tbl: TABLES.keys)
                           .order(Sequel[:events][:id])
                           .select(:tbl, :row_id, :at, :actor).all
        end

        # {id => [first written, last written]} as Time.
        def times(rows, ids)
            rows.group_by { ids.fetch(key(it)) }
                .transform_values do |list|
                    list.map { Time.at(it[:at] / 1000.0) }.minmax
                end
        end

        # The item the last write of a session or of the command line
        # touched; nil when none was.
        def here(rows, ids)
            row = rows.reverse.find { !it[:actor].start_with?("viewer:") }
            row && ids.fetch(key(row))
        end

        def key(row) = row.values_at(:tbl, :row_id)

        # [[Z<n>, line, why]] of the live noticed lines, why the reason
        # the user kept it for (nil when they did not).
        def noticed(snapshot)
            snapshot.live_noticed.map do |row|
                ["Z#{row[:id]}", row[:line], row[:kept_why]]
            end
        end
    end
end
