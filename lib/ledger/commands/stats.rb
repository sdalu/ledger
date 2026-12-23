# frozen_string_literal: true

require "json"

require "ledger/abandon"
require "ledger/commands/stats_assessed"
require "ledger/commands/stats_outcomes"
require "ledger/stats"

module Ledger
    module Commands
        # `stats [PATH] [--json]`: the pieces and returns per route, one row
        # per group, over every ledger, live and closed, or one ledger: a live
        # one by its address, any one by L<id>; over every ledger, a last
        # line counts the closed ones, finished and abandoned (Abandon).
        # The dispatches announced get a section of their own, `by
        # assessment` (StatsAssessed), the outcomes recorded a section
        # `outcomes` (StatsOutcomes).
        # Reads only: no event, no beat, no outcome.
        class Stats < CLI::Command
            USAGE = "[PATH]"
            SUMMARY = "the pieces per route over every ledger or one: " \
                      "pieces, ready and unsent, returns by cause; and by " \
                      "assessment, the dispatches by highest axis and model"
            LEDGER = /\AL([1-9]\d*)\z/
            HEAD = %w[route pieces unsent returns].freeze

            private

            def flags(parser)
                parser.on("--json", "JSON v1") { @opts[:json] = true }
            end

            def run(path = nil)
                ids = ledgers(path)
                stats = Ledger::Stats.new(journal.db, ids)
                assessed = assessed(stats, ids)
                @outcomes = StatsOutcomes.new(journal.db, ids, all: path.nil?)
                closed = path ? nil : closed_counts
                print(stats.groups, assessed, closed)
            end

            def print(groups, assessed, closed)
                return json(groups, assessed, closed) if @opts[:json]

                text(groups, assessed, closed)
            end

            def assessed(stats, ids)
                StatsAssessed.new(Ledger::Stats::Assessments.new(journal.db,
                                                                 ids,
                                                                 stats.tracks))
            end

            # Over every ledger, the closed ones: {finished:, abandoned:}.
            def closed_counts
                db = journal.db
                ids = db[:ledgers].exclude(closed_at: nil).select_map(:id)
                abandoned = Abandon.ids(db, ids).size
                { finished: ids.size - abandoned, abandoned: }
            end

            def closed_line(counts)
                "closed ledgers: #{counts[:finished]} finished, " \
                    "#{counts[:abandoned]} abandoned"
            end

            def ledgers(path)
                return journal.db[:ledgers].select_map(:id) unless path

                match = LEDGER.match(path)
                row = match ? journal.ledger_by_id(match[1].to_i) : nil
                [(row || journal.ledger(path))[:id]]
            end

            # `closed` only over every ledger.
            def json(groups, assessed, closed)
                @out.puts JSON.generate(
                    schema: Render::Json::SCHEMA, kind: "stats",
                    groups: groups.map { group(it) },
                    assessments: assessed.json, outcomes: @outcomes.json,
                    **({ closed: } if closed)
                )
                0
            end

            # The route table, the sections by assessment and of the
            # outcomes, the closed ledgers last.
            def text(groups, assessed, closed)
                @out.puts table(groups)
                [assessed.text, @outcomes.text].compact.each do |section|
                    @out.puts "", section
                end
                @out.puts closed_line(closed) if closed
                0
            end

            def group(group)
                { route: group.route, pieces: group.pieces,
                  unsent: group.unsent, returns: group.returns }
            end

            # The groups as a table (StatsTable).
            def table(groups)
                StatsTable.text([HEAD, *groups.map { cells(it) }])
            end

            def cells(group)
                [group.route, group.pieces.to_s, group.unsent.to_s,
                 StatsTable.returns(group.returns)]
            end
        end
    end
end
