# frozen_string_literal: true

# The outcomes kind `threads` (docs/journal.md, section 1): an event of a
# mechanism of the threads design, one countable row each, rule
# `MECHANISM.EVENT`. SQLite cannot change a CHECK in place: the table is
# made again under the wider list and the rows copied as they were.

Sequel.migration do
    up do
        create_table(:outcomes_new) do
            primary_key :id
            foreign_key :ledger_id, :ledgers
            String :session
            Integer :at, null: false
            String :kind, null: false
            String :rule, null: false
            String :ref
            String :detail
            constraint :outcomes_kind,
                       kind: %w[refusal flag_on flag_off hook practice
                                threads]
            constraint :outcomes_ref, <<~SQL
                ref IS NULL OR (ref GLOB '[PO][1-9]*' AND
                                substr(ref, 2) NOT GLOB '*[^0-9]*')
            SQL
        end
        run("INSERT INTO outcomes_new SELECT * FROM outcomes")
        drop_table(:outcomes)
        rename_table(:outcomes_new, :outcomes)
        add_index(:outcomes, %i[ledger_id kind])
    end

    down do
        create_table(:outcomes_new) do
            primary_key :id
            foreign_key :ledger_id, :ledgers
            String :session
            Integer :at, null: false
            String :kind, null: false
            String :rule, null: false
            String :ref
            String :detail
            constraint :outcomes_kind,
                       kind: %w[refusal flag_on flag_off hook practice]
            constraint :outcomes_ref, <<~SQL
                ref IS NULL OR (ref GLOB '[PO][1-9]*' AND
                                substr(ref, 2) NOT GLOB '*[^0-9]*')
            SQL
        end
        run("INSERT INTO outcomes_new SELECT * FROM outcomes " \
            "WHERE kind IN ('refusal', 'flag_on', 'flag_off', 'hook', " \
            "'practice')")
        drop_table(:outcomes)
        rename_table(:outcomes_new, :outcomes)
        add_index(:outcomes, %i[ledger_id kind])
    end
end
