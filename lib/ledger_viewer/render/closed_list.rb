# frozen_string_literal: true

require_relative "helpers"
require_relative "reading"

module LedgerViewer
    module Render
        # The page of closed ledgers, the last closed first: a row each of
        # its id, title, project, the day it closed, how (finished or
        # abandoned) and the criteria met. Each links to its read-only page.
        class ClosedList
            def initialize(scope, page)
                @scope = scope
                @page = page
            end

            # closed: the Ledgers::Closed list; readings: {entry id => its
            # JSON v1 document}.
            def html(closed, readings)
                rows = closed.map do |one|
                    row(one, Reading.new(readings.fetch(one.entry.id)))
                end
                body = @scope.partial("closed/body", rows:)
                @page.html(title: "Closed ledgers", body:, stamp: "",
                           closed: true)
            end

            private

            def row(closed, reading)
                entry = closed.entry
                counts = reading.counts
                @scope.partial(
                    "closed/row",
                    id: entry.id, title: title(entry, reading),
                    project: Helpers.project_name(entry.project, entry.path),
                    on: closed.closed_at.localtime.strftime("%Y-%m-%d"),
                    how: closed.abandoned ? "abandoned" : "finished",
                    met: "#{counts.crit_met}/#{counts.crit}"
                )
            end

            # The last goal's title; the project's name without one.
            def title(entry, reading)
                goal = reading.goals.last
                text = goal && goal["title"].to_s
                return text unless text.to_s.empty?

                Helpers.project_name(entry.project, entry.path)
            end
        end
    end
end
