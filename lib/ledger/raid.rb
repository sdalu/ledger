# frozen_string_literal: true

module Ledger
    # What Derive says for RAID beyond the risk a row carries: when a
    # piece was last touched (how long a stalled one has been). Mixed
    # into Derive, which gives `snapshot` and, for the time, the events
    # (`@activity`).
    module Raid
        # When an event last touched the piece (ms): its row, or one of
        # its rows in the piece tables.
        def touched_at(piece)
            raise ArgumentError, "the times need the events" unless @activity

            @activity.touched[piece[:id]]
        end
    end
end
