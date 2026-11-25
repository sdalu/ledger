# frozen_string_literal: true

# The step a piece out is being worked on at (docs/journal.md, section
# 1): set by `piece P<n> --doing STEP`, cleared by an empty STEP and by
# any status but out. The session sets and clears it for its own work;
# what a delegate is seen doing is never written here (the hooks keep
# it in `delegates/`, beside the journal).

Sequel.migration do
    change do
        alter_table(:pieces) do
            add_column :doing, String # P, NULL or non-empty
        end
    end
end
