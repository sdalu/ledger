# frozen_string_literal: true

require "ledger/threads_events"

module Ledger
    module Commands
        # `code-false-positive PATH CODE [WHY]`: the `titled-codes` Stop
        # hook was wrong to refuse CODE, which is no item's or is named
        # as it should be; recorded as a `replies.code-false-positive`
        # event of the ledger, WHY its detail. No ledger is written.
        class CodeFalsePositive < CLI::Command
            USAGE = "PATH CODE [WHY]"
            SUMMARY = "record that the titled-codes hook was wrong to " \
                      "refuse CODE in a reply; writes no ledger"

            private

            def run(path, code, why = nil)
                code = line(code, "the code")
                id = journal.ledger(path)[:id]
                written = ThreadsEvents.record(
                    mechanism: "replies", event: "code-false-positive",
                    ref: code, detail: why && line(why, "WHY"),
                    ledger_id: id, path: journal.path, err: @err
                )
                return 1 unless written

                @out.puts "code-false-positive: #{code} recorded"
                0
            end
        end
    end
end
