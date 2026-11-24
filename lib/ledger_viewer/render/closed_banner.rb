# frozen_string_literal: true

require_relative "helpers"
require_relative "why"

module LedgerViewer
    module Render
        # What a closed ledger's page puts above its head: the crumbs
        # through the list of closed ledgers, and the banner that says
        # when and how it closed.
        module ClosedBanner
            module_function

            # `closed` is the Ledgers::Closed of the ledger `entry`.
            def html(entry, closed)
                name = Helpers.project_name(entry.project, entry.path)
                Why.crumbs(entry.id, name) + banner(closed)
            end

            # "Closed DATE, finished" or "Closed DATE, abandoned".
            def banner(closed)
                how = closed.abandoned ? "abandoned" : "finished"
                date = closed.closed_at.localtime.strftime("%Y-%m-%d")
                tone = closed.abandoned ? " is-abandoned" : ""
                %(<p class="closed-banner#{tone}" role="status">) +
                    "Closed #{date}, #{how}</p>"
            end
        end
    end
end
