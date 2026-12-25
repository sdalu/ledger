# frozen_string_literal: true

require "sequel"

require "ledger"
require "ledger/derive"
require "ledger/freshness"
require "ledger/hooks/places"
require "ledger/outcomes"
require "ledger/render/markdown"
require "ledger/viewer_state"

module Ledger
    module Hooks
        # One of the session's ledgers as a hook reads it: its address,
        # its Snapshot, and (unless asked not to) its Derive and its
        # Freshness::Mark, which its status line carries.
        Found = Data.define(:address, :snapshot, :derive, :freshness,
                            :session) do
            def status_line
                down = ViewerState.down?(journal: Journal.path, session:,
                                         ledger_id: snapshot.ledger_id)
                Derive::StatusLine.new(derive, freshness:,
                                               viewer_down: down).to_s
            end

            def waiting_text = Derive::StatusLine.new(derive).waiting_text
        end

        # The session's ledgers (the old `ledgers()` locator): the live
        # ledgers whose place is the payload's cwd, cwd/.claude or its
        # scratchpad_dir, in that order. The journal is opened read-only
        # and never created: no file, no ledgers, and the hook passes.
        module Ledgers
            module_function

            def read(payload, derive: true, now: Write.now)
                path = Journal.path
                return [] unless File.file?(path)
                db = Sequel.sqlite(path, readonly: true)
                rows(db, places(payload)).map do |row|
                    found(db, row, derive ? now : nil, payload)
                end
            ensure
                db&.disconnect
            end

            def places(payload) = Places.of(payload)

            def rows(db, places)
                db[:ledgers].where(place: places, closed_at: nil).all
                            .sort_by { [places.index(it[:place]), it[:name]] }
            end

            # NOW nil: the Derive and the mark are left out (a hook that
            # needs none of the events).
            def found(db, row, now, payload)
                snapshot = Snapshot.read(db, row[:id])
                address = Address.of(row)
                Found.new(address: address.to_s, snapshot:,
                          derive: now && Derive.read(db, snapshot, now:),
                          freshness: now && mark(db, row[:id], payload),
                          session: Outcomes.session(payload))
            end

            # The ledger's last write and stale mark, for the payload's
            # session.
            def mark(db, id, payload)
                Freshness.read(db, id, journal: Journal.path,
                                       session: Outcomes.session(payload))
            end
        end
    end
end
