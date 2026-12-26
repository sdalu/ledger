# frozen_string_literal: true

# How ledgers sit to one another (docs/journal.md, section 1): a ledger
# may be a subproject of another (its primary parent: a ledger, and
# optionally one of that ledger's goals) and may be related to others.
# One table, `ledger_relations`, one row per link, owned by the ledger
# that set it (so its events, its snapshot and its undo carry the row):
# `kind` is `parent` or `related`, `other_id` the ledger it points to,
# `goal_id` the parent's goal (a parent link only). A ledger has one
# parent at most; a related link is symmetric, read from either end, and
# set once. A ledger is no relation of itself. Whether the parent is a
# live ledger, whether it loops, and whether the goal is done are
# questions of the command that writes a row, not CHECKs: they depend on
# other rows. Purging a ledger takes the rows that point at it (a link is
# nothing without its other end) and leaves a parent link whose goal was
# purged pointing at the ledger alone.

Sequel.migration do
    change do
        create_table(:ledger_relations) do
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            String :kind, null: false # parent | related
            foreign_key :other_id, :ledgers, null: false, on_delete: :cascade
            foreign_key :goal_id, :goals, on_delete: :set_null
            unique %i[ledger_id kind other_id]
            constraint :ledger_relations_kind, kind: %w[parent related]
            constraint :ledger_relations_other, "other_id <> ledger_id"
            constraint :ledger_relations_goal,
                       "goal_id IS NULL OR kind = 'parent'"
        end
        add_index :ledger_relations, :ledger_id,
                  unique: true, where: { kind: "parent" },
                  name: :ledger_relations_one_parent
        add_index :ledger_relations, :other_id
    end
end
