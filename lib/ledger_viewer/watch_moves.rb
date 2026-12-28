# frozen_string_literal: true

require_relative "changed_items"
require_relative "render/stamp"

module LedgerViewer
    # What moved between two reads of the live ledgers: each ledger whose
    # version changed, with its URL id, its version (nil once it is no
    # longer live), the item codes its events touched (ChangedItems) and
    # its own stamp.
    # Nothing is said at the first read, which only fixes what is known.
    class WatchMoves
        def initialize(ledgers)
            @ledgers = ledgers
            @known = nil
        end

        # The moves of ENTRIES since the last call.
        def of(entries)
            known = @known
            @known = entries.to_h { [it.id, it.version] }
            return [] unless known

            moved(entries, known) + gone(known)
        end

        private

        def moved(entries, known)
            entries.reject { known[it.id] == it.version }.map do |entry|
                changed = known.key?(entry.id) ? touched(entry, known) : []
                { ledger: entry.id, version: entry.version, changed:,
                  stamp: Render::Stamp.of([entry]) }
            end
        end

        def gone(known)
            (known.keys - @known.keys).map do |ledger|
                { ledger:, version: nil, changed: [],
                  stamp: Render::Stamp.ledger([], ledger) }
            end
        end

        def touched(entry, known)
            ChangedItems.of(@ledgers.journal.db, entry.ledger_id,
                            event_of(known[entry.id]), event_of(entry.version))
        rescue Sequel::Error
            []
        end

        # The event id a version starts with.
        def event_of(version) = version.to_s[/\A\d+/].to_i
    end
end
