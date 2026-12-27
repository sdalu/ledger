# frozen_string_literal: true

require_relative "attachments"
require_relative "commit_diff"
require_relative "decisions"
require_relative "entry"
require_relative "links"
require_relative "raid_fold"
require_relative "record_builds"
require_relative "record_states"
require_relative "reading"
require_relative "running"
require_relative "serving"
require_relative "sourced"
require_relative "status"
require_relative "terms"
require_relative "text"
require_relative "why"

module LedgerViewer
    module Render
        # Done and on record: the folds holding what is settled, the
        # criteria marked, the pieces closed, the constraints, facts,
        # decisions and what was left out of scope.
        class Record
            include RecordStates

            DASH = /\A- /

            # `noticed` is [[Z<n>, line]] of the live noticed lines: with
            # it the out-of-scope list carries their codes. `marked` says
            # whether a row carries its attachments marker, which opens the
            # pane: a page without a pane has none.
            def initialize(kit, noticed = [], marked: true)
                @noticed = noticed
                @scope = kit.scope
                @reading = kit.reading
                @lid = kit.lid
                @kit = kit
                @mockups = kit.mockups
                @raid_fold = RaidFold.new(kit, marked:)
                @entry = Entry.new(@scope)
                @diff = CommitDiff.new(@scope)
                rows(kit, marked)
            end

            def html
                head = "<h2 id=\"record\">#{@scope.icon("archive")}" \
                       "Done and on record</h2>"
                head + folds.compact.filter_map { fold(*it) }.join
            end

            RAID_TITLE = "Risks, decisions by me, open questions, issues, " \
                         "dependencies"

            private

            # The builders of the rows that need more than the entry.
            def rows(kit, marked)
                @marked = marked
                @serving = Serving.new(@scope, @reading)
                @decisions = Decisions.new(@scope, @entry, @lid, kit.mockups)
                @sourced = Sourced.new(@scope, @entry)
            end

            def folds
                reading = @reading
                [raid, ["criteria-met", "Criteria marked", marked],
                 ["pieces-settled", "Pieces done, dropped or kept", settled],
                 ["builds", "Builds", RecordBuilds.new(reading, @entry).rows],
                 *lines("constraints", "Constraints", reading.constraints),
                 *lines("facts", "Facts", reading.facts),
                 ["decisions", "Decisions", decisions,
                  reading.decisions.length],
                 ["scope", "Out of scope, noticed", scope_rows,
                  reading.scope_lines.length]]
            end

            # The RAID fold, or nil when it would be empty.
            def raid
                body, count = @raid_fold.html
                return unless body

                ["raid", RAID_TITLE, body, count]
            end

            def lines(key, title, list)
                [[key, title, @sourced.html(list), list.length]]
            end

            def fold(key, title, rows, count = rows.length)
                return if rows.empty?

                body = rows.is_a?(String) ? rows : list(rows)
                @scope.partial("ledger/record_fold",
                               { lid: @lid, key:, title: "#{title} (#{count})",
                                 body: })
            end

            def list(rows) = "<ul class=\"entries\">#{rows.join}</ul>"

            # A line of the ledger without its list dash.
            def undashed(line) = line.sub(DASH, "")

            def plain(lines)
                lines.map { @entry.html(text: undashed(it)) }
            end

            def decisions
                @decisions.html(@reading.decisions, @reading.decision_ids)
            end

            def marked
                met = @reading.criteria.select { %w[x -].include?(it["mark"]) }
                met.map { marked_row(it) }
            end

            def marked_row(criterion)
                done = criterion["mark"] == "x"
                meta, fold = @serving.of(criterion)
                @entry.html(
                    cls: done ? "is-done" : "", meta:, fold:,
                    tag: "#{criterion["id"]} #{done ? "met" : "not met"}",
                    text: Reading.criterion(criterion),
                    anchor: "crit-#{criterion["id"]}"
                )
            end

            def settled
                shut = @reading.pieces.reject do |piece|
                    Reading::IN_FLIGHT.include?(piece["status"])
                end
                shut.map { settled_row(it) }
            end

            def settled_row(piece)
                @entry.html(tag: piece["id"], text: Reading.what(piece),
                            anchor: "piece-#{piece["id"]}",
                            why: Running.html(piece) +
                                 Why.icon(@lid, piece["id"]) + marker(piece),
                            by: @kit.ties.successor(piece),
                            fold: fold_of(piece), lead: @kit.lead.piece(piece),
                            **state_fields(piece), **Links.fields(piece))
            end

            # The marker of PIECE, empty on a page without a pane.
            def marker(piece)
                return "" unless @marked

                Attachments.marker(piece["attachments"], piece["id"])
            end

            # What a settled row folds: its ties, RAID line, mockups and
            # the diff its commits landed.
            def fold_of(piece)
                @kit.ties.piece(piece) + @kit.raid.piece(piece) +
                    @mockups.settled(piece) + @diff.committed(piece)
            end
        end
    end
end
