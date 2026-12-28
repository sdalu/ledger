# frozen_string_literal: true

require_relative "closed_banner"
require_relative "code_facts"
require_relative "goals"
require_relative "head"
require_relative "ledger_page"
require_relative "mute"
require_relative "nav"
require_relative "record"
require_relative "unmet"

module LedgerViewer
    module Render
        # A closed ledger's page: the old ledger page, read-only. It has no
        # form, no button that posts, no waker, no inbox and no section
        # of what waits: a banner says when and how it closed, and the
        # script leaves it as drawn. One per request, for its ledger.
        class ClosedPage < LedgerPage
            REST = "</div></div>"

            # closed: the Ledgers::Closed the page draws.
            def initialize(scope, page, ledgers, config, closed)
                super(scope, page, ledgers, config)
                @closed = closed
            end

            # The page of the closed ledger `entry`, its document `data`;
            # `scripts`: the script that draws the tip of its codes.
            def html(entry, data, stamp, token, scripts: [])
                reading = Reading.new(data)
                facts = CodeFacts.read(@ledgers, entry, data)
                body = body(entry, reading, token, facts)
                name = Helpers.project_name(entry.project, entry.path)
                @page.html(title: "Ledger #{name}", body: body.join, stamp:,
                           closed: true, scripts:)
            end

            private

            # A closed ledger's page has no pane: its codes are no links.
            def inert? = true

            # [the top half of the body, the rest of it].
            def body(entry, reading, token, facts)
                kit = kit(entry, reading, token, facts)
                head = Head.new(kit, entry, "", on: nil)
                [ClosedBanner.html(entry, @closed) + head.html +
                    layout(kit),
                 Record.new(kit, marked: false).html + REST]
            end

            def layout(kit)
                goals = Goals.new(kit.scope, kit.blocks, kit.lid)
                kit.scope.partial(
                    "ledger/layout",
                    { lid: kit.lid, waiting: "", below: "",
                      nav: Nav.new(kit, closed: true).html, note: "",
                      goals: goals.html(kit.reading.goals),
                      criteria: criteria(kit) }
                )
            end

            # The criteria not met, under the Goal; none once nothing
            # remains.
            def criteria(kit)
                kit.reading.settled? ? "" : Unmet.new(kit).html
            end

            # The muted builders stand in for the forms: none is drawn.
            def forms(*) = Mute.builders
        end
    end
end
