# frozen_string_literal: true

require "ledger/threads_events"

module Ledger
    module Triggers
        # The outcome rows of a trigger's life (`triggers.armed`, `.fired`,
        # `.picked`, `.folded`, docs/journal.md, section 1): `armed` is
        # written by the command that arms it; the others by the first
        # command that reads the trigger in that stage (one found picked
        # that was never seen fired gets both rows). A stage is written
        # once for each arming: a row of the same rule, item and detail is
        # not written again.
        module Recorder
            # The stages a trigger in a state has been through after armed.
            STAGES = { armed: [], fired: %w[fired], picked: %w[fired picked],
                       folded: %w[fired folded] }.freeze

            module_function

            # ENTRIES, a {id => Entry}, as the rows they lack, in the
            # journal at PATH; -> how many were written.
            def call(db, entries, ledger_id:, path:, err: $stderr)
                return 0 if entries.empty?

                due = lacking(entries, seen(db, ledger_id))
                due.count do |ref, event, detail|
                    ThreadsEvents.record(mechanism: "triggers", event:, ref:,
                                         detail:, ledger_id:, path:, err:)
                end
            end

            # [[ref, event, detail]] of the rows ENTRIES say were due.
            def lacking(entries, seen)
                due = entries.values.flat_map do |entry|
                    STAGES.fetch(entry.state).map do |event|
                        [entry.id, event, entry.detail]
                    end
                end
                due - seen
            end

            # The [ref, event, detail] of the rows already written.
            def seen(db, ledger_id)
                rows = db[:outcomes].where(ledger_id:, kind: "threads")
                                    .where(Sequel.like(:rule, "triggers.%"))
                                    .select_map(%i[ref rule detail])
                rows.map do |ref, rule, detail|
                    [ref, rule.delete_prefix("triggers."), detail]
                end
            end
        end
    end
end
