# frozen_string_literal: true

module LedgerViewer
    module Render
        # What the band of the ledger's page says beyond the tree, as the
        # JSON the script draws it from: the pieces in flight, the figures
        # that were the old page's tiles, the checks failing, the entries
        # sent and not filed, and the items whose fired trigger the user
        # has picked up (a note sent, not filed).
        module ThreadsBand
            FIGURES = %i[pieces verified kept crit crit_met planned out
                         blocked deferred].freeze
            PICKUP = /\APick up ([GPOUZ][1-9]\d*):/

            module_function

            def of(reading)
                { flight: reading.flight.map { flight(it) },
                  figures: reading.figures.to_h.slice(*FIGURES),
                  fails: reading.failing.map { it.values_at(0, 1) },
                  sent: reading.said_count, pickups: pickups(reading) }
            end

            def flight(piece)
                doing = piece["doing"].to_s
                { id: piece["id"], title: piece["title"],
                  status: piece["status"],
                  next: doing.empty? ? piece["plan"] : doing }
            end

            def pickups(reading)
                reading.inbox.reject { it["taken"] }.filter_map do |entry|
                    entry["text"].to_s[PICKUP, 1]
                end
            end
        end
    end
end
