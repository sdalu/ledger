# frozen_string_literal: true

require "ledger/commands/action_take_write"
require "ledger/commands/heard"
require "ledger/thread_drop"
require "ledger/threads_events"

module Ledger
    module Commands
        # `not-a-thread PATH CODE [--why WORDS] [--quote TEXT]`: an item
        # taken for a thread that is none, undone in one write: a planned
        # piece dropped, a noticed line retired. Refused on a piece out or
        # done, and on an ask, which stays (ThreadDrop). The correction is
        # a decision by me; `--quote` is the user's word that said so,
        # checked as any quote is (Heard).
        # Records a `threads.not-a-thread` outcome once the write is
        # committed. `--take N<n>` takes the viewer's entry for it
        # (ActionTakeWrite).
        class NotAThread < CLI::Command
            include ActionTakeWrite
            include Heard

            USAGE = "PATH CODE"
            SYNOPSIS = "PATH P<n>|Z<n> [--why WORDS] [--quote TEXT]"
            SUMMARY = "an item that is no thread: a planned piece dropped, " \
                      "a noticed line retired; a decision by me records it"
            OPTIONS = {
                why: ["--why WORDS", "why it is no thread"],
                quote: ["--quote TEXT", "the user's word that said so, " \
                                        "verbatim"],
                said_in: Heard::SAID_IN
            }.freeze

            private

            def flags(parser) = dry_run(parser)

            def acting(own)
                ActionTake::Acting.new(action: "not-a-thread", item: own)
            end

            def run(path, code)
                why, quote = words
                result = write(path, own: code) do |change|
                    ThreadDrop.new(change).call(code, why:, quote:)
                end
                emit(result, path, first: "not a thread: #{code} " \
                                          "(#{result.value.done})")
                record(result, code, why)
                0
            end

            # The reason and the user's word as given, each one line; the
            # word checked against the transcript.
            def words
                why = line(@opts[:why], "--why") if @opts.key?(:why)
                quote = line(@opts[:quote], "--quote") if @opts.key?(:quote)
                quoted!(quote) if quote
                [why, quote]
            end

            def record(result, code, why)
                return if result.dry

                ThreadsEvents.record(
                    mechanism: "threads", event: "not-a-thread", ref: code,
                    detail: why, ledger_id: result.after.ledger_id,
                    path: journal.path, err: @err
                )
            end
        end
    end
end
