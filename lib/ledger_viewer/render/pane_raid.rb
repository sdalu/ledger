# frozen_string_literal: true

require_relative "raid"
require_relative "reading"
require_relative "ties"

module LedgerViewer
    module Render
        # The RAID line (risk with its meter, issues, dependencies, what led
        # to it, how long it has waited or stalled) and the ties of a piece
        # or a question, as two lines of its pane's Where it stands. Their
        # links to the cards of the old page lead to the item in the tree.
        class PaneRaid
            CARD = /href="#(?:q|p|piece)-([A-Z]\d+)"/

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
                html.empty? ? [] : [[name, linked(html)]]
            end

            def linked(html)
                html.gsub(CARD, 'href="#outline/\1" data-pick="\1"')
            end
        end
    end
end
