# frozen_string_literal: true

require_relative "helpers"
require_relative "reading"

module LedgerViewer
    module Render
        # The page of closed ledgers, the last closed first: a row each of
        # its id, title, project, the day it closed, how (finished or
        # abandoned) and the criteria met. Each links to its read-only page.
        class ClosedList
            # What a row says of the ledger beyond its entry: its title and
            # the criteria it met.
            Summary = Data.define(:title, :met)

            # The Summary of the ledger `entry`, read as `reading`.
            def self.summary(entry, reading)
                counts = reading.counts
                Summary.new(title: title(entry, reading),
                            met: "#{counts.crit_met}/#{counts.crit}")
            end

            # The last goal's title; the project's name without one.
            def self.title(entry, reading)
                goal = reading.goals.last
                text = goal && goal["title"].to_s
                return text unless text.to_s.empty?

                Helpers.project_name(entry.project, entry.path)
            end

            def initialize(scope, page)
                @scope = scope
                @page = page
            end

            # closed: the Ledgers::Closed list; summaries: {entry id => its
            # Summary}.
            def html(closed, summaries)
                rows = closed.map do |one|
                    row(one, summaries.fetch(one.entry.id))
                end
                body = @scope.partial("closed/body", rows:)
                @page.html(title: "Closed ledgers", body:, stamp: "",
                           closed: true)
            end

            private

            def row(closed, summary)
                entry = closed.entry
                @scope.partial(
                    "closed/row",
                    id: entry.id, title: summary.title,
                    project: Helpers.project_name(entry.project, entry.path),
                    on: closed.closed_at.getlocal.strftime("%Y-%m-%d"),
                    how: closed.abandoned ? "abandoned" : "finished",
                    met: summary.met
                )
            end
        end
    end
end
