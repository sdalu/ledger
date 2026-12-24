# frozen_string_literal: true

require "date"
require "time"

require_relative "age"

module LedgerViewer
    module Render
        # The ledger's last write as a page says it: `Last written HH:MM`
        # (the ISO date before the time when it is not today), then,
        # when the session worked on while the ledger stood still,
        # `stale since HH:MM` (Ledger::Freshness). The times are ages
        # (Age.of), so the page script re-draws them as the day turns.
        # The header calls it, and so may any page that shows a ledger.
        module Written
            module_function

            # WRITTEN: a Time; STALE_SINCE: an ISO 8601 time, nil when the
            # ledger is not stale; -> HTML, the stale part in its own span.
            def html(written, stale_since = nil)
                stale = (stale_span(Time.iso8601(stale_since)) if
                         stale_since)
                "Last written #{clock(written)}#{stale}"
            end

            def stale_span(time)
                %(<span class="stale"> · stale since #{clock(time)}</span>)
            end

            # TIME as `HH:MM`, or `YYYY-MM-DD HH:MM` when it is not today.
            def clock(time)
                time = time.localtime
                today = time.to_date == Date.today
                Age.of(time.strftime(today ? "%H:%M" : "%F %H:%M"))
            end
        end
    end
end
