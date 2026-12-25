# frozen_string_literal: true

require "json"

module Ledger
    module Triggers
        # What the journal's events say of the rows a trigger watches: the
        # changes of a ledger's pieces, questions, `tree` rows and piece
        # commits, in event order.
        class History
            WATCHED = %w[pieces questions tree piece_commits].freeze

            # One change of a row: the event `id`, its time and actor, and
            # the row as it was and became (a Hash, nil for none).
            Change = Data.define(:id, :at, :actor, :before, :after)

            COLUMNS = [Sequel[:events][:id], :at, :actor, :tbl, :row_id,
                       :before, :after].freeze

            def initialize(db, ledger_id)
                @db = db
                @ledger_id = ledger_id
            end

            # The changes of TABLE's row ROW_ID, or of every row of it.
            def changes(table, row_id = nil)
                return by_row[[table, row_id]] || [] if row_id

                by_row.select { |(tbl, _), _| tbl == table }.values.flatten
                      .sort_by(&:id)
            end

            # The first event of the session SESSION after the event
            # AFTER_ID: its time.
            def first_by(session, after_id)
                @db[:events].where(ledger_id: @ledger_id,
                                   actor: "session:#{session}")
                            .where { id > after_id }.min(:at)
            end

            private

            # {[table, row id] => the changes}.
            def by_row
                @by_row ||= rows.each_with_object({}) do |row, out|
                    id, at, actor, tbl, row_id, before, after = row
                    (out[[tbl, row_id]] ||= []) << Change.new(
                        id, at, actor, parse(before), parse(after)
                    )
                end
            end

            def rows
                @db[:event_rows].join(:events, id: :event_id)
                                .where(ledger_id: @ledger_id, tbl: WATCHED)
                                .order(Sequel[:events][:id],
                                       Sequel.lit("event_rows.rowid"))
                                .select_map(COLUMNS)
            end

            def parse(json) = (JSON.parse(json) if json)
        end
    end
end
