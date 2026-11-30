# frozen_string_literal: true

# A piece's context (docs/journal.md, section 1): plain words on where
# the piece sits, what is seen today and why it is wanted, set by `piece
# --context TEXT` and shown first on its card. NULL on a piece written
# before this migration, and on one whose context was cleared.

Sequel.migration do
    change do
        alter_table(:pieces) do
            add_column :context, String # P, NULL or non-empty
        end
    end
end
