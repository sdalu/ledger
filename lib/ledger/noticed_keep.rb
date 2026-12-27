# frozen_string_literal: true

require "ledger/expiry"

module Ledger
    # A noticed line the user kept, inside the caller's write (a Change):
    # the line stays on the live list, marked with the user's reason
    # (`kept_why`). `edit PATH Z<n> --keep WHY` files the viewer's `keep`
    # entry with it.
    #
    #     NoticedKeep.call(change, "Z3", "the fix waits for the release")
    module NoticedKeep
        # The mark a kept line carries in the lists that show it.
        FORMAT = " [kept: %s]"

        module_function

        # The mark of ROW, or nothing when it is not kept.
        def mark(row) = (format(FORMAT, row[:kept_why]) if row[:kept_why])

        # Z<n> of the write's ledger kept for WHY; refused when it is not
        # this ledger's, out of the live list or already kept.
        def call(change, code, why)
            row = row(change, code)
            unless Expiry.live?(row)
                raise Refused, "#{code} is already out of the live list " \
                               "(#{Expiry.mark(row).strip})"
            end
            raise Refused, "#{code} is already kept: #{row[:kept_why]}" if
                row[:kept_why]

            change.update(:noticed, row[:id], kept_why: why)
        end

        def row(change, code)
            found = change.db[:noticed].where(ledger_id: change.ledger_id,
                                              id: code[1..].to_i).first
            raise Refused, "#{code} is not this ledger's" unless found

            found
        end
    end
end
