# frozen_string_literal: true

require "ledger/render/refs"

module Ledger
    module Render
        class Json
            # A piece's gates, its helper's report and its staged diff:
            # `gates`, one per name in the order first recorded, each
            # with the time of its state; `report`, its status line and
            # the lines after it, or null; `diff`, the diff captured for
            # its commit word (piece --diff), or null; `place` and `branch`
            # name the checkout it was read in, null on an older capture.
            class Gates
                def initialize(snapshot, context)
                    @context = context
                    @gates = Refs.group(snapshot.piece_gates, :piece_id)
                    @reports = snapshot.piece_reports.to_h do |row|
                        [row[:piece_id], row]
                    end
                    @diffs = snapshot.piece_diffs.to_h do |row|
                        [row[:piece_id], row]
                    end
                end

                def call(piece)
                    { gates: @gates.fetch(piece[:id], []).map { gate(it) },
                      report: report(@reports[piece[:id]]),
                      diff: diff(@diffs[piece[:id]]) }
                end

                private

                def gate(row)
                    { name: row[:name], state: row[:state],
                      detail: row[:detail], at: at(row) }
                end

                def report(row)
                    return unless row

                    { status: row[:status], lines: row[:body].to_s.split("\n"),
                      at: at(row) }
                end

                # The text may be cut: `size` is the whole diff's bytes.
                def diff(row)
                    return unless row

                    { tree: row[:tree], repo: row[:repo], place: row[:place],
                      branch: row[:branch], size: row[:size],
                      text: row[:diff], at: at(row) }
                end

                def at(row)
                    Json.time(@context.events.dig(row[:event_id], :at))
                end
            end
        end
    end
end
