# frozen_string_literal: true

# The staged diff a piece awaiting its commit word would commit
# (docs/journal.md, section 1): one row per piece, a later capture
# replacing it. `piece P<n> --awaits commit` and `piece P<n> --diff`
# write it: the text of `git diff --cached`, cut at 512 KiB, the index's
# tree (`git write-tree`) and the id of the repository's gate stamps file.

Sequel.migration do
    change do
        create_table(:piece_diffs) do # piece --diff, piece --awaits commit
            primary_key :id
            foreign_key :piece_id, :pieces, null: false, unique: true
            foreign_key :event_id, :events, null: false # the last capture
            String :tree, null: false # git write-tree of the index
            String :repo, null: false # the stamps file's name (GateStamp)
            String :diff, null: false # the text, whole or cut
            Integer :size, null: false # bytes of the whole diff
            constraint :piece_diffs_tree, "tree NOT GLOB '*[^0-9a-f]*' " \
                                          "AND length(tree) >= 40"
            constraint :piece_diffs_diff, "diff <> ''"
            constraint :piece_diffs_size, "size > 0"
        end
    end
end
