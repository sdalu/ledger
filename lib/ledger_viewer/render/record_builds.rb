# frozen_string_literal: true

require_relative "builds_line"

module LedgerViewer
    module Render
        # The Record tab's Builds fold: each piece that builds questions
        # (piece --builds), with the questions it builds and whether each
        # is open or answered, so a start that waits on an answer is
        # listed where the pieces are.
        class RecordBuilds
            # `entry`: the Entry that draws a row.
            def initialize(reading, entry)
                @reading = reading
                @entry = entry
            end

            # The rows, one per piece that builds a question.
            def rows
                @reading.pieces.reject { it["builds"].empty? }.map do |piece|
                    @entry.html(tag: piece["id"], text: piece["title"],
                                meta: meta(piece),
                                anchor: "rec-builds-#{piece["id"]}")
                end
            end

            private

            def meta(piece)
                "builds #{BuildsLine.text(@reading, piece)}"
            end
        end
    end
end
