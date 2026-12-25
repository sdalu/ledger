# frozen_string_literal: true

require "ledger/threads_events"

module Ledger
    module ThreadFlags
        # The `threads.flagged` rows (docs/journal.md, section 1): a flag
        # found by a command is recorded once for each item, each rule
        # and each local day; its detail is the rule and the day. Not
        # inside a transaction of the caller's: its lock would make the
        # outcome's own write wait out the busy timeout.
        class Recorder
            # JOURNAL holds the ledger LEDGER_ID; NOW is in ms.
            def initialize(journal, ledger_id:, now:, err: $stderr)
                @journal = journal
                @ledger_id = ledger_id
                @day = Time.at(now / 1000).strftime("%F")
                @err = err
            end

            # FLAGS (Flag) not yet recorded today; -> how many were
            # written.
            def call(flags)
                return 0 if flags.empty? || @journal.db.in_transaction?

                seen = written
                flags.count do |flag|
                    detail = "#{flag.rule} #{@day}"
                    next false if seen.include?(fold(flag, detail))

                    write(flag, detail)
                end
            end

            private

            # The [ref, detail] a flag is stored as.
            def fold(flag, detail) = ThreadsEvents.fold_ref(flag.ref, detail)

            def write(flag, detail)
                ThreadsEvents.record(mechanism: "threads", event: "flagged",
                                     ref: flag.ref, detail:,
                                     ledger_id: @ledger_id,
                                     path: @journal.path, err: @err)
            end

            # The [ref, detail] of the rows already written.
            def written
                @journal.db[:outcomes]
                        .where(ledger_id: @ledger_id, kind: "threads",
                               rule: "threads.flagged")
                        .select_map(%i[ref detail])
            end
        end
    end
end
