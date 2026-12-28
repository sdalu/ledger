# frozen_string_literal: true

require_relative "raid"
require_relative "reading"
require_relative "ties"

module LedgerViewer
    module Render
        # The RAID line (risk with its meter, issues, dependencies, what led
        # to it, how long it has waited or stalled) and the ties of a piece
        # or a question, as two lines of its pane's Where it stands.
        class PaneRaid
            def initialize(scope, reading)
                @reading = reading
                @raid = Raid.new(scope, reading)
                @ties = Ties.new(scope, reading)
            end

            # [[name, html]] for the item whose row is `row`, of `kind`
            # (:piece or :question); none for any other.
            def facts(kind, row)
                case kind
                when :piece then piece(row)
                when :question then one("RAID", @raid.question(row))
                else []
                end
            end

            private

            def piece(row)
                flight = Reading::IN_FLIGHT.include?(row["status"])
                one("RAID", @raid.piece(row, flight:)) +
                    one("Ties", @ties.piece(row))
            end

            def one(name, html)
                html.empty? ? [] : [[name, html]]
            end
        end
    end
end
