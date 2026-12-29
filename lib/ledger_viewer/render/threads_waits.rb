# frozen_string_literal: true

require_relative "raid_depends"

module LedgerViewer
    module Render
        # What each item waits on, for the threads page's Map to draw as
        # links: the ids a piece in flight waits for (its `after`), the open
        # questions a piece builds (`piece --builds`) and the piece an open
        # question is answered by (its `by`), those not settled only, as the
        # RAID line's Dependencies say them (RaidDepends).
        module ThreadsWaits
            module_function

            # {id => [ids it waits on]}; an item that waits on nothing has
            # no key.
            def of(reading)
                waits = RaidDepends.flight(reading).to_h do |piece|
                    [piece["id"], unsettled(reading, piece["after"])]
                end
                building(reading, waits)
                questions(reading).each { |id, by| waits[id] = by }
                waits.reject { |_, ids| ids.empty? }
            end

            # WAITS with the open questions each piece builds added to it.
            def building(reading, waits)
                reading.pieces.each do |piece|
                    open = reading.open_built(piece)
                    waits[piece["id"]] = [*waits[piece["id"]], *open]
                end
            end

            def questions(reading)
                reading.questions.to_h do |question|
                    [question["id"], unsettled(reading, [question["by"]])]
                end
            end

            # The ids of IDS (nil among them for none) not settled.
            def unsettled(reading, ids)
                ids.compact.reject { reading.settled[it] }
            end
        end
    end
end
