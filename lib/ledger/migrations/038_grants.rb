# frozen_string_literal: true

# The user's standing grant (docs/journal.md, section 1): one row per
# ledger, the actions (`commit`, `push`, `merge`, as `allow` lists them)
# the word-gate hook lets through without a word on a piece, and the last
# day it holds (`until_date`, YYYY-MM-DD, null for no end). `event_id` is
# the event of the `allow` that filed it; a revoke deletes the row, so
# no row is no grant. The ledgers written before have none.

Sequel.migration do
    change do
        create_table(:grants) do
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false, unique: true
            String :actions, null: false # commit, push, merge, in that order
            String :until_date           # YYYY-MM-DD; null: no end
            foreign_key :event_id, :events, null: false
            constraint :grants_actions,
                       actions: ["commit", "push", "merge", "commit,push",
                                 "commit,merge", "push,merge",
                                 "commit,push,merge"]
            constraint :grants_until,
                       "until_date IS NULL OR until_date LIKE '____-__-__'"
        end
    end
end
