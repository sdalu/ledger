# frozen_string_literal: true

# The user's asks (docs/journal.md, section 1): `U<n>`, one row per ask
# the user made, its title in their words, the answer the session gave
# and the times it moved through its states. The counters' kind CHECK
# gains `U` and each ledger's counter starts at zero. `under_id` is the
# row id of the item the ask sits under (its kind in `under_kind`), so
# a renumbered item keeps its asks; the item is no foreign key, three
# tables being possible. SQLite changes a CHECK only by dropping and
# adding it on the counters, as migrations 006 and 027 did.

sql_list = ->(words) { words.map { "'#{it}'" }.join(",") }
kinds = sql_list.call(%w[P O D C F N X G U])
before = sql_list.call(%w[P O D C F N X G])
states = %w[asked answered read superseded acted-on]

Sequel.migration do
    up do
        create_table(:asks) do
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            Integer :n, null: false          # U<n>
            String :title, null: false       # P, the user's words
            String :quote, null: false       # V, the message it came from
            String :under_kind               # P, O or G; NULL: under no item
            Integer :under_id                # the row id in that item's table
            String :state, null: false, default: "asked"
            String :answer                   # V; set with answered_at
            Bignum :asked_at, null: false    # ms
            Bignum :answered_at
            Bignum :read_at
            String :read_by                  # page (a read entry) or word
            Bignum :acted_at
            foreign_key :superseded_by, :asks
            foreign_key :repeat_of, :asks    # the earlier ask `--new` repeats
            unique %i[ledger_id n]
            constraint :asks_title, "title <> ''"
            constraint :asks_quote, "quote <> ''"
            constraint :asks_state, state: states
            constraint :asks_under, <<~SQL
                (under_kind IS NULL) = (under_id IS NULL) AND
                (under_kind IS NULL OR under_kind IN ('P', 'O', 'G'))
            SQL
            constraint :asks_answer, <<~SQL
                (answer IS NULL) = (answered_at IS NULL) AND
                (answer IS NULL OR answer <> '')
            SQL
            constraint :asks_read,
                       "(read_at IS NULL) = (read_by IS NULL) AND " \
                       "(read_by IS NULL OR read_by IN ('page', 'word'))"
            constraint :asks_superseded,
                       "(state = 'superseded') = (superseded_by IS NOT NULL)"
        end
        alter_table(:counters) do
            drop_constraint :counters_kind
            add_constraint :counters_kind, "kind IN (#{kinds})"
        end
        run <<~SQL
            INSERT INTO counters (ledger_id, kind, last)
            SELECT id, 'U', 0 FROM ledgers
        SQL
    end

    down do
        from(:event_rows).where(tbl: "asks").delete
        drop_table(:asks)
        from(:counters).where(kind: "U").delete
        alter_table(:counters) do
            drop_constraint :counters_kind
            add_constraint :counters_kind, "kind IN (#{before})"
        end
    end
end
