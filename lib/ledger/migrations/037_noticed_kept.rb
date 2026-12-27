# frozen_string_literal: true

# A noticed line the user kept (docs/journal.md, section 1): `kept_why`,
# the reason the user gave for keeping it, null for a line nobody kept.
# A kept line stays on the live list; the mark is the user's, filed by a
# session from the viewer's `keep` entry (`edit PATH Z<n> --keep WHY`).
# The lines written before are not kept.

Sequel.migration do
    change do
        alter_table(:noticed) do
            add_column :kept_why, String # P, non-empty with it
            add_constraint :noticed_kept_why,
                           "kept_why IS NULL OR kept_why <> ''"
        end
    end
end
