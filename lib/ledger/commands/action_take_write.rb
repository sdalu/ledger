# frozen_string_literal: true

require "ledger/commands/action_take"

module Ledger
    module Commands
        # `--take N<n>` of the commands that file a tree action: the entries
        # are taken in the command's own write, after what it writes, and
        # the line `taken: N<n>; pending: ...` is printed (ActionTake). A
        # command includes this module, which registers the flag, and says
        # what it does in `acting`.
        module ActionTakeWrite
            include ActionTake

            private

            def write(path, own: nil, &block)
                return super if takes.empty?

                super do |change|
                    value = block.call(change)
                    file_entries(change, acting(own))
                    value
                end
            end

            # The flag, with the command's own.
            def values(parser)
                super
                take_flag(parser)
            end

            # What the command does to OWN, the item it writes (nil for a
            # new one): an ActionTake::Acting, nil when its flags file no
            # action.
            def acting(_own) = nil

            def emit(result, path, first: nil, lines: [])
                lines += [take_line(result.after, takes)] if
                    takes.any? && !result.dry
                super
            end
        end
    end
end
