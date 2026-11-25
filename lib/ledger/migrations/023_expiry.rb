# frozen_string_literal: true

# Facts and noticed lines that expire on a named event, and a retire
# word (docs/journal.md, section 1): `--until P<n>:commit|verified` on
# `fact`, `noticed` and `edit` names the piece and the event; the write
# that records the event marks the line done with its own id
# (done_event_id). `retire` marks a line retired with its event and
# why. A done or retired line leaves the live lists and stays in the
# history and in `show --all`.

Sequel.migration do
    change do
        %i[facts noticed].each do |table|
            alter_table(table) do
                add_foreign_key :until_piece_id, :pieces # NULL: no expiry
                add_column :until_kind, String # P, commit | verified
                add_foreign_key :done_event_id, :events # the event reached
                add_foreign_key :retired_event_id, :events # `retire`
                add_column :retired_why, String # P, non-empty with it
            end
        end
    end
end
