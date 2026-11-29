# frozen_string_literal: true

# Where a piece's captured diff was read (docs/journal.md, section 1):
# the checkout's path and its branch, so the commit card names the tree
# a commit word would commit from. Both are NULL on a row captured
# before this migration, and `branch` on a capture made on a detached
# HEAD.

Sequel.migration do
    change do
        alter_table(:piece_diffs) do
            add_column :place, String # the checkout's top directory, or NULL
            add_column :branch, String # its checked-out branch, or NULL
        end
    end
end
