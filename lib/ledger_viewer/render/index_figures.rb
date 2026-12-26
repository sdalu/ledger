# frozen_string_literal: true

require_relative "standing"

module LedgerViewer
    module Render
        # The six states a row of the index says, as counts: what waits on
        # the user (`waiting`, with the start of the oldest wait), then
        # what is open, parked, fired (a parked item whose trigger
        # happened) and flagged (by the ledger's own checks). Zero is
        # left out of what a row says; two Figures add up (`plus`), which
        # is how a row rolls up what sits under it.
        Figures = Data.define(:waiting, :oldest, :open, :parked, :fired,
                              :flagged) do
            def self.none = new(0, nil, 0, 0, 0, 0)

            def plus(other)
                mine = to_h
                sums = (members - [:oldest]).to_h do |name|
                    [name, mine[name] + other.to_h[name]]
                end
                with(oldest: [oldest, other.oldest].compact.min, **sums)
            end

            def quiet? = waiting.zero?
        end

        # The Figures of one ledger, from its Reading and what waits in it
        # (IndexWaits).
        class IndexFigures
            OPEN = %w[planned out back blocked].freeze

            def initialize(reading, waits)
                @reading = reading
                @waits = waits
            end

            def figures
                owed = @waits.owed
                Figures.new(waiting: owed.length,
                            oldest: owed.filter_map(&:since).min,
                            open:, parked: (parked - fired).length,
                            fired: fired.length, flagged:)
            end

            private

            # The pieces going on: not put to the user's word, not held.
            def open
                @reading.pieces.count do |piece|
                    OPEN.include?(piece["status"]) && !held?(piece) &&
                        piece["awaits"].empty?
                end
            end

            # The ids of the pieces deferred or held.
            def parked
                @reading.pieces.select { parked?(it) }.map { it["id"] }
            end

            def parked?(piece)
                piece["status"] == "deferred" ||
                    (OPEN.include?(piece["status"]) && held?(piece))
            end

            def held?(piece) = !piece["hold"].nil?

            # The ids whose fired trigger waits for the user.
            def fired
                @waits.owed.select { it.tag.start_with?("trigger") }.map(&:id)
            end

            def flagged = @reading.tree.values.count { !it["flags"].empty? }
        end
    end
end
