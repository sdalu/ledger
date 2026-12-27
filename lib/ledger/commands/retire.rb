# frozen_string_literal: true

require "ledger/commands/action_take_write"

module Ledger
    module Commands
        # `retire PATH F<n>|Z<n> --why WORDS`: a fact or a noticed line
        # that no longer holds, out of the live lists, kept in the
        # history and in `show --all`. An event like any other: `undo`
        # and `restore` take it back. A decision or piece that cites the
        # fact keeps its reference. `--take N<n>` on a noticed line takes
        # the viewer's entry that opened it as a thread (the thread is
        # written first, with `piece new` or `ask`).
        class Retire < CLI::Command
            include ActionTakeWrite

            USAGE = "PATH ID"
            SYNOPSIS = "PATH F<n>|Z<n> --why WORDS"
            SUMMARY = "retire a fact or noticed line: out of the live " \
                      "lists, kept in the history and in show --all"
            OPTIONS = { why: ["--why WORDS", "why it is retired"] }.freeze
            ID = /\A(?:F(?<n>[1-9]\d*)|Z(?<z>[1-9]\d*))\z/

            private

            def flags(parser) = dry_run(parser)

            # The line the viewer sent to open, retired once it is one.
            def acting(own)
                return unless own.start_with?("Z")

                ActionTake::Acting.new(action: "open", item: own)
            end

            def run(path, id)
                match = ID.match(id) or
                    refuse("the target is F<n> or Z<n>, a fact or a noticed " \
                           "line")
                why = line(need(:why), "--why")
                result = write(path, own: id) do |change|
                    retire(change, match, id, why)
                end
                emit(result, path, lines: ["retired: #{id}"])
                0
            end

            def retire(change, match, id, why)
                table, row = find(change, match, id)
                unless Expiry.live?(row)
                    refuse("#{id} is already out of the live list " \
                           "(#{Expiry.mark(row).strip})")
                end
                event = change.event_id
                change.update(table, row[:id], retired_why: why,
                                               retired_event_id: event)
            end

            def find(change, match, id)
                return change.resolve(id) if match[:n]

                row = journal.db[:noticed].where(ledger_id: change.ledger_id,
                                                 id: match[:z].to_i).first
                refuse("#{id} is not this ledger's") unless row
                [:noticed, row]
            end
        end
    end
end
