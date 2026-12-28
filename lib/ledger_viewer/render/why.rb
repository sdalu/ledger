# frozen_string_literal: true

require_relative "text"

module LedgerViewer
    module Render
        # The way from a piece or a decision to its links page
        # (/l/LID/why/ID, LinksGraph): what led to it, what it led to.
        module Why
            # The ids that have a links page: a piece or a decision.
            STARTABLE = /\A[PX][1-9]\d*\z/
            # A closed ledger's id (its row, L<n>): never a live ledger's,
            # whose id is ten hex digits.
            CLOSED = /\AL[1-9]\d*\z/

            module_function

            # The ledger's page: a live one's, or a closed one's.
            def base(lid) = CLOSED.match?(lid) ? "/closed/#{lid}" : "/l/#{lid}"

            def path(lid, id) = "#{base(lid)}/why/#{id}"

            # The ledger page's crumbs line, the ledger named after them
            # (a closed one's after the list of closed ledgers).
            def crumbs(lid, name)
                ledger = %(<a href="#{base(lid)}">#{Text.escape(name)}</a>)
                closed = ' / <a href="/closed">Closed ledgers</a>' if
                    CLOSED.match?(lid)
                %(<p class="crumbs"><a href="/">All ledgers</a>#{closed} / ) +
                    "#{ledger}</p>"
            end

            # Where `id` stands on its ledger's page: a live ledger's page
            # selects the piece, or reveals the decision's record; a
            # closed one's has a piece's card and a decision's row in the
            # record (its place among `decisions`, the ids in row order).
            def card(lid, id, decisions)
                return live_card(lid, id) unless CLOSED.match?(lid)

                at = "piece-#{id}"
                at = "dec-#{decisions.index(id)}" if id.start_with?("X")
                "#{base(lid)}##{at}"
            end

            def live_card(lid, id)
                at = id.start_with?("X") ? "record/#{id}" : "outline/#{id}"
                "/l/#{lid}##{at}"
            end

            # The named link of a pane to the links page of piece `id`, ""
            # for an item that has none.
            def link(lid, id)
                return "" unless STARTABLE.match?(id)

                said = "Why #{id}, and what it led to"
                %(<a class="thr-why" href="#{path(lid, id)}" ) +
                    %(aria-label="#{said}">Why</a>)
            end

            # The icon beside an id chip that leads to its links page, the
            # sentence it stands for as its title and accessible name.
            def icon(lid, id)
                said = "Why #{id}, and what it led to"
                %(<a class="why-icon" href="#{path(lid, id)}" ) +
                    %(title="#{said}" aria-label="#{said}">) +
                    "#{Icons.icon("route")}</a>"
            end
        end
    end
end
