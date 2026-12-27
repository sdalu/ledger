# frozen_string_literal: true

module LedgerViewer
    module Render
        # Whether the ledger can be closed, for the band's Waiting on you
        # panel: when every criterion is marked, no piece is in flight and
        # no question is open, Ready for `bin/ledger close` when the status
        # line proposes the close, else what still holds it, as the status
        # line says it (the entries sent and not filed, or a --final rule).
        module Closing
            READY = "Nothing waits: every criterion marked, no piece in " \
                    "flight, no question open. Ready for bin/ledger close."
            VIEWER = "from the viewer: "
            FINAL = "bin/ledger check --final still fails"

            module_function

            # {ready:, said:} of `reading`, nil while something remains.
            def of(reading)
                return unless reading.settled?
                return { ready: true, said: READY } if reading.ready_to_close?

                { ready: false, said: "Not yet: #{holds(reading.status)}." }
            end

            def holds(status)
                ids = viewer(status)
                return FINAL if ids.empty?

                refs = ids.join(", ")
                if ids.length == 1
                    "an entry from you waits to be filed (#{refs})"
                else
                    "entries from you wait to be filed (#{refs})"
                end
            end

            # The entries sent and not filed, as the status line names them.
            def viewer(status)
                part = status.split(" · ").find { it.start_with?(VIEWER) }
                part ? part.delete_prefix(VIEWER).split(", ") : []
            end
        end
    end
end
