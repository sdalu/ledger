# frozen_string_literal: true

require "sequel"

require "ledger"
require "ledger/series"
require "ledger/threads_events"

module Ledger
    module Hooks
        # The push word of a series (Series): `word --series ... --word
        # commit,push` or `push`. It is ready for a push once every live
        # piece the series names holds a commit, and the push the word-gate
        # hook lets through spends it: the hook writes no ledger, so the
        # spending is a `words.series-consumed` outcome, detail `series
        # EVENT: push`, which `show` and the close read (Series.spent).
        # A push spends every series ready when it goes.
        module SeriesPush
            module_function

            # The [ledger id, event id] of each series of FOUND ready for
            # a push and not spent yet.
            def ready(found)
                return [] unless File.file?(Journal.path)

                db = Sequel.sqlite(Journal.path, readonly: true)
                found.flat_map { ready_in(db, it.snapshot) }
            ensure
                db&.disconnect
            end

            def ready_in(db, snapshot)
                spent = Series.spent(db, snapshot.ledger_id)
                Series.groups(snapshot).filter_map do |group|
                    next unless ready?(snapshot, group, spent)

                    [snapshot.ledger_id, group.event_id]
                end
            end

            # Whether GROUP carries a push word nothing spent, and every
            # live piece it names (one at least) holds a commit.
            def ready?(snapshot, group, spent)
                group.words.include?("push") &&
                    !spent.include?(group.event_id) &&
                    group.rows.any? { Series.live?(snapshot, it) } &&
                    Series.committed?(snapshot, group)
            end

            # Records the series of SPENT ([ledger id, event id]) spent by
            # the push just let through; nothing for none.
            def spend(spent, err: nil)
                spent.each do |ledger_id, event|
                    ThreadsEvents.record(
                        mechanism: Series::MECHANISM, event: "series-consumed",
                        detail: "series #{event}: push", ledger_id:,
                        path: Journal.path, err:
                    )
                end
            end
        end
    end
end
