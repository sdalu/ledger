# frozen_string_literal: true

require "ledger/thread_flags_growth"
require "ledger/thread_flags_record"
require "ledger/thread_flags_twins"
require "ledger/tree"

module Ledger
    # The flags the tree of a ledger raises on itself (docs/journal.md,
    # section 5, the thread rules): an unopened thread nobody touched for
    # 14 days is listed for a drop, a goal holding more than three side
    # goals or a thread untouched for 7 days with live threads under it
    # is flagged for a split or a close, and a live ledger whose goal
    # matches another live ledger's at the same place is flagged as a
    # duplicate. A flag only says; nothing is dropped, split or closed
    # by it. Derived at each read from the rows and the clock, never
    # stored.
    #
    #     twins = ThreadFlags.twins(db, snapshot)
    #     ThreadFlags.read(snapshot, now:, twins:)
    #     # => [#<data ThreadFlags::Flag rule="side-goals", ref="G1", ...>]
    module ThreadFlags
        DAY = 86_400_000
        # How long an unopened thread may go untouched, and a thread with
        # live threads under it.
        UNOPENED_MS = 14 * DAY
        STALE_MS = 7 * DAY
        # How many side goals a goal holds before it is flagged.
        SIDE_GOALS = 3
        RULES = %w[unopened-untouched side-goals thread-untouched
                   duplicate-goal].freeze

        # `rule` one of RULES, `ref` the item it sits on (G1, P3, Z2),
        # `text` what to do, in words that do not change with the clock.
        Flag = Data.define(:rule, :ref, :text)

        module_function

        # [Flag] of SNAPSHOT at NOW ms, none for a closed ledger; TWINS the
        # other live ledgers at its place (`twins`).
        def read(snapshot, now:, twins: [])
            return [] if snapshot.ledger[:closed_at]

            entries = Tree.read(snapshot)
            live = Growth.live(snapshot)
            [*Growth.unopened(snapshot, entries, now),
             *Growth.sides(entries, live),
             *Growth.stale(entries, live, now),
             *Twins.flags(snapshot, twins)]
        end

        # The other live ledgers at SNAPSHOT's place, with their latest
        # goal: [{id:, address:, title:, quote:}].
        def twins(db, snapshot) = Twins.read(db, snapshot)

        # `2 flagged: G1, Z3` for the items FLAGS sit on (the status
        # line's clause); nil when there are none.
        def clause(flags)
            refs = flags.map(&:ref).uniq
            return if refs.empty?

            "#{refs.size} flagged: #{refs.join(", ")}"
        end

        # FLAGS recorded as `threads.flagged` rows, once for each item, rule
        # and day, in JOURNAL: -> how many were written.
        def record(journal, flags, **) = Recorder.new(journal, **).call(flags)

        # DERIVE's flags, recorded as `record` does, for SNAPSHOT's ledger,
        # the clock being the write path's.
        def record_for(journal, snapshot, derive, **)
            record(journal, derive.flags, ledger_id: snapshot.ledger_id,
                                          now: Write.now, **)
        end
    end
end
