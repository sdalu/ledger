# frozen_string_literal: true

require "ledger/asks"

module Ledger
    module Render
        # The open asks in the Markdown (Markdown includes it): under each
        # item the asks asked, or answered and not read, as indented lines
        # `  - U3 title — state`; those under no item in a block of their
        # own. Uses the snapshot and `labelled` of the class.
        module AskLines
            private

            # The open asks (asked, or answered and not read) of each
            # item, as indented lines under its own; those under no item
            # in a block of their own, when there are any.
            def open_asks
                @open_asks ||= open_rows.group_by do |row|
                    row.values_at(:under_kind, :under_id)
                end
            end

            def open_rows
                @snapshot.asks.select { Asks::OPEN.include?(it[:state]) }
            end

            def ask_lines(kind, row)
                open_asks.fetch([kind, row[:id]], []).map do |ask|
                    "  - #{Asks.line(ask)}"
                end
            end

            # Each row's line, then its asks.
            def with_asks(kind, rows, builder)
                rows.flat_map { [builder.call(it), *ask_lines(kind, it)] }
            end

            def loose_asks
                rows = open_asks.fetch([nil, nil], [])
                return [] if rows.empty?

                [labelled("Asks", rows.map { "- #{Asks.line(it)}" })]
            end
        end
    end
end
