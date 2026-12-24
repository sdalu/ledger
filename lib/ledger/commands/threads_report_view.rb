# frozen_string_literal: true

require "ledger/commands/stats_assessed"
require "ledger/threads_events"

module Ledger
    module Commands
        # What `threads-report` prints of its lines (ThreadsReport::Line):
        # a table of mechanisms with their measure, one of every event,
        # or the same as JSON.
        class ThreadsReportView
            UNITS = { "poll" => "polls/h", "code" => "what-is-code/h",
                      "stale" => "stale/h", "repeat" => "repeats/h" }.freeze
            NOT_MEASURED = "not measured yet"
            HEAD = ["mechanism", "fired", "acted on", "measure", "baseline",
                    "window"].freeze

            NO_BASELINE = "no baseline given"

            # GIVEN: a baseline was read.
            def initialize(lines, given:)
                @lines = lines
                @given = given
            end

            def text
                [StatsTable.text([HEAD, *@lines.map { cells(it) }],
                                 right: [1, 2]),
                 "", "events", StatsTable.text(events, right: [1])]
            end

            def json = @lines.map { entry(it) }

            private

            def entry(line)
                measure = line.measure
                { mechanism: line.mechanism, fired: line.fired,
                  acted: line.acted, events: line.counts,
                  measure: measure&.to_h }
            end

            def cells(line)
                measure = line.measure
                [line.mechanism, line.fired.to_s, acted(line),
                 *(measure ? measure_cells(measure) : %w[- - -])]
            end

            def acted(line)
                return "-" if ThreadsEvents::MECHANISMS
                              .fetch(line.mechanism).acted.empty?

                line.acted.to_s
            end

            def measure_cells(measure)
                missing = @given ? "-" : NO_BASELINE
                [UNITS.fetch(measure.name), rate(measure.baseline, missing),
                 rate(measure.window, NOT_MEASURED)]
            end

            def rate(value, missing) = value ? format("%.2f", value) : missing

            def events
                rows = @lines.flat_map do |line|
                    line.counts.map do |event, count|
                        ["#{line.mechanism}.#{event}", count.to_s]
                    end
                end
                [%w[event count], *rows]
            end
        end
    end
end
