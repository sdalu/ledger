# frozen_string_literal: true

require "ledger/commands/action_take_write"
require "ledger/thread_merge"
require "ledger/threads_events"

module Ledger
    module Commands
        # `merge PATH CODE --into CODE`: a piece folded into another
        # piece, a question into another question, of one ledger, in one
        # write. The items under it and its asks move under the target;
        # the piece ends obsolete, obsoleted by the target, the question
        # closed as answered by a decision by me naming it. Refused for a
        # code of another ledger, the item itself, one of its own
        # descendants, and an item that is done (ThreadMerge). Records a
        # `threads.merged` outcome once the write is committed. `--take
        # N<n>` takes the viewer's merge entry for it (ActionTakeWrite).
        class Merge < CLI::Command
            include ActionTakeWrite

            USAGE = "PATH CODE"
            SYNOPSIS = "PATH CODE --into CODE"
            SUMMARY = "fold a piece or question into another of the same " \
                      "ledger: what is under it and its asks move to the " \
                      "target, the piece ends obsolete by it, the question " \
                      "answered by it"
            OPTIONS = { into: ["--into CODE",
                               "P<n> or O<n>, the thread it is folded " \
                               "into"] }.freeze

            private

            def flags(parser) = dry_run(parser)

            def acting(own)
                into = @opts[:into].to_s.strip
                ActionTake::Acting.new(action: "merge", item: own,
                                       fields: { "into" => into })
            end

            def run(path, code)
                into = need(:into).to_s.strip
                result = write(path, own: code) do |change|
                    ThreadMerge.new(change).call(code, into)
                end
                emit(result, path, first: "merged: #{code} into #{into}",
                                   lines: [summary(result.value)])
                record(result, code, into)
                0
            end

            def summary(moved)
                "moved: #{moved.children} under it, #{moved.asks} asks, " \
                    "#{moved.waits} waits and builds"
            end

            # Not for a dry run: nothing was written.
            def record(result, code, into)
                return if result.dry

                ThreadsEvents.record(
                    mechanism: "threads", event: "merged", ref: code,
                    detail: "into #{into}",
                    ledger_id: result.after.ledger_id, path: journal.path,
                    err: @err
                )
            end
        end
    end
end
