# frozen_string_literal: true

require_relative "icons"
require_relative "text"

module LedgerViewer
    module Render
        # The icon in a piece's header that says it is being worked on: a
        # turning icon for the session's own step (`piece --doing`), a gate
        # running (`piece --gate NAME: running`, or a named command a
        # delegate's call is running, as the hooks saw it) and a delegate
        # seen acting; a still, muted clock once a piece out has had no
        # delegate call for the quiet limit (the document's `seen`, set by
        # Ledgers#observed). The step is its title and accessible name.
        module Running
            # Statuses in which a gate may be running.
            GATED = %w[out back].freeze

            module_function

            # The icon of PIECE (a document's piece), "" when nothing is
            # being worked on.
            def html(piece)
                kind, label = state(piece)
                return "" unless kind

                said = Text.escape(label)
                icon = Icons.icon(kind == :quiet ? "clock" : "loader-circle")
                %(<span class="run is-#{kind}" role="img" title="#{said}" ) +
                    %(aria-label="#{said}">#{icon}</span>)
            end

            # [:running | :quiet, the step in words], nil for none.
            def state(piece) = own(piece) || gate(piece) || delegate(piece)

            # The session's own step; the column is set only on a piece out,
            # back, or verified and not yet committed.
            def own(piece)
                step = piece["doing"].to_s.strip
                return if step.empty?

                [:running, "Working on it: #{step}"]
            end

            def gate(piece)
                return unless GATED.include?(piece["status"])

                running = piece.fetch("gates", [])
                               .find { it["state"] == "running" }
                name = running ? running["name"] : piece.dig("seen", "gate")
                [:running, "Gate running: #{name}"] if name
            end

            def delegate(piece)
                seen = piece["seen"]
                return unless seen && piece["status"] == "out"
                return [:quiet, quiet(seen)] if seen["quiet"]

                [:running, "Delegate at work: last call #{seen["last_tool"]}"]
            end

            def quiet(seen) = "Quiet for #{seen["quiet"]} min: no delegate call"
        end
    end
end
