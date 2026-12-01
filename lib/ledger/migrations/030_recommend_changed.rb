# frozen_string_literal: true

# A question's recommendation that moved (docs/journal.md, section 1):
# `ask PATH O<n> --recommend "LABEL, why" --reason TEXT` keeps the
# recommendation it replaced and why, so the question says that it moved.
# NULL on a question whose recommendation never changed.

Sequel.migration do
    change do
        alter_table(:questions) do
            add_column :recommend_was, String    # the replaced recommend
            add_column :recommend_reason, String # why it was replaced
        end
    end
end
