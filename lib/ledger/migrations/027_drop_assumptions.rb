# frozen_string_literal: true

# The assumptions practice removed (HISTORY.md): its three tables
# dropped, the event rows that changed them deleted (undo and restore
# would otherwise reach for tables that are gone), each ledger's A
# counter deleted and the counters' kind CHECK back to the kinds still
# counted. The links table never held an assumption, and the events and
# outcomes that name `assume` stay as the history they are.

sql_list = ->(words) { words.map { "'#{it}'" }.join(",") }
kinds = sql_list.call(%w[P O D C F N X G])
tables = %w[assumption_sees assumption_links assumptions]

Sequel.migration do
    up do
        from(:event_rows).where(tbl: tables).delete
        tables.each { drop_table(it.to_sym) }
        from(:counters).where(kind: "A").delete
        alter_table(:counters) do
            drop_constraint :counters_kind
            add_constraint :counters_kind, "kind IN (#{kinds})"
        end
    end
end
