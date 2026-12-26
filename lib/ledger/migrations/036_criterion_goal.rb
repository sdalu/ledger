# frozen_string_literal: true

# A criterion tied to a goal (docs/journal.md, section 1): `criteria.goal_id`,
# the goal block the criterion was written under, null for none. The
# criteria written before are tied to the goal that was the latest when
# their event wrote them: the newest goal of their ledger first written
# at or before the criterion's own first write. A criterion the events do
# not carry, or one written before every goal, stays tied to none. A goal
# that is purged leaves the criterion tied to none.

Sequel.migration do
    up do
        alter_table(:criteria) do
            add_foreign_key :goal_id, :goals, on_delete: :set_null
        end
        written = lambda do |table|
            first = Sequel.function(:min, Sequel[:events][:at]).as(:at)
            from(:event_rows).join(:events, id: :event_id)
                             .where(Sequel.lit("+event_rows.tbl") => table,
                                    before: nil)
                             .group(Sequel[:event_rows][:row_id])
                             .select(Sequel[:event_rows][:row_id], first)
                             .to_hash(:row_id, :at)
        end
        goals = written.call("goals")
        written.call("criteria").each do |id, at|
            row = self[:criteria].where(id:).first or next
            tied = self[:goals].where(ledger_id: row[:ledger_id]).order(:id)
                               .select_map(:id)
                               .select { goals.fetch(it, 0) <= at }.last
            self[:criteria].where(id:).update(goal_id: tied) if tied
        end
    end

    down do
        alter_table(:criteria) { drop_foreign_key :goal_id }
    end
end
