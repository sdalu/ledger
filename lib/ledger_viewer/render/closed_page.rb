# frozen_string_literal: true

require_relative "closed_banner"
require_relative "ledger_page"
require_relative "mute"

module LedgerViewer
    module Render
        # A closed ledger's page: the ledger page read-only. It has no
        # form, no button that posts, no waker, no inbox and no section
        # of what waits: a banner says when and how it closed, and the
        # script leaves it as drawn. One per request, for its ledger.
        class ClosedPage < LedgerPage
            # closed: the Ledgers::Closed the page draws.
            def initialize(scope, page, ledgers, config, closed)
                super(scope, page, ledgers, config)
                @closed = closed
            end

            private

            def look = { closed: true }
            def top(entry) = ClosedBanner.html(entry, @closed)

            # No session is woken for a closed ledger.
            def waker(*) = ["", { on: nil }]

            # Nothing waits on a closed ledger.
            def sections(*) = ["", ""]

            def nav(kit) = Nav.new(kit, closed: true).html
            def rest(kit) = Record.new(kit, marked: false).html + REST

            # The muted builders stand in for the forms: none is drawn.
            def forms(*) = Mute.builders
        end
    end
end
