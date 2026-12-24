# frozen_string_literal: true

# The ledger as a tree (docs/journal.md, section 1): the fields a thread
# of the work carries, in one table keyed by the item's kind and id, and
# `parent` as a link kind beside answers, replaces, rests_on and led_to.
# `tree` holds, per item (a goal G, piece P, question O, ask U or noticed
# line Z, by the id of its row), the next step, the return point (where
# to go back to), the time it was last written and a trigger column
# reserved for a later piece, unused. An item has a row once it is
# written; those that exist now get one, their time that of their last
# event. The `links` CHECK gains the parent edge, a goal, piece,
# question or noticed line under a goal, piece or question; one parent
# per item. SQLite changes a CHECK only by dropping and adding it on the
# table, as migrations 006 and 027 did.

items = %w[G P O U Z].map { "'#{it}'" }.join(",")
ends = <<~SQL
    (kind = 'answers' AND from_kind = 'X' AND to_kind = 'O')
    OR (kind = 'replaces' AND from_kind = to_kind
        AND from_kind IN ('X','O'))
    OR (kind = 'rests_on' AND from_kind = 'X'
        AND to_kind IN ('F','C'))
    OR (kind = 'led_to' AND from_kind = 'X'
        AND to_kind IN ('P','O'))
SQL
parent = <<~SQL
    OR (kind = 'parent' AND from_kind IN ('G','P','O','Z')
        AND to_kind IN ('G','P','O'))
SQL
# Item kind => the table of its rows, for the backfill.
tables = { "G" => "goals", "P" => "pieces", "O" => "questions",
           "U" => "asks", "Z" => "noticed" }

Sequel.migration do
    up do
        create_table(:tree) do
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            String :item_kind, null: false       # G P O U Z
            Integer :item_id, null: false        # the row id in its table
            String :next_step                    # P; NULL or non-empty
            String :return_point                 # P; NULL or non-empty
            String :trigger                      # reserved, unused
            Bignum :touched_at, null: false      # ms, the item's last write
            unique %i[ledger_id item_kind item_id]
            constraint :tree_kind, "item_kind IN (#{items})"
            constraint :tree_next, "next_step IS NULL OR next_step <> ''"
            constraint :tree_return,
                       "return_point IS NULL OR return_point <> ''"
        end
        alter_table(:links) do
            drop_constraint :links_ends
            add_constraint :links_ends, "#{ends} #{parent}"
        end
        add_index :links, %i[ledger_id from_kind from_row],
                  unique: true, where: { kind: "parent" },
                  name: :links_one_parent
        tables.each do |kind, table|
            run <<~SQL
                INSERT INTO tree (ledger_id, item_kind, item_id, touched_at)
                SELECT i.ledger_id, '#{kind}', i.id,
                       COALESCE((SELECT MAX(e.at) FROM event_rows r
                                   JOIN events e ON e.id = r.event_id
                                  WHERE r.tbl = '#{table}'
                                    AND r.row_id = i.id),
                                (SELECT l.created_at FROM ledgers l
                                  WHERE l.id = i.ledger_id))
                  FROM #{table} i
            SQL
        end
    end

    down do
        from(:event_rows).where(tbl: "tree").delete
        from(:links).where(kind: "parent").delete
        drop_index :links, %i[ledger_id from_kind from_row],
                   name: :links_one_parent
        alter_table(:links) do
            drop_constraint :links_ends
            add_constraint :links_ends, ends
        end
        drop_table(:tree)
    end
end
