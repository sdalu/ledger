# frozen_string_literal: true

require_relative "text"

module LedgerViewer
    module Render
        # What a card draws in place of a staged diff that an earlier card
        # on the page already shows: one line naming that card, linked.
        module SameTree
            module_function

            # FIRST: the id of the card that draws the diff; STALE: the
            # card's own gate-stamp line, "" when it has none.
            def html(first, stale)
                id = Text.escape(first)
                link = %(<a href="#p-#{id}">#{id}</a>)
                '<section class="commit-diff is-same" aria-label="Staged ' \
                    'diff"><p class="commit-diff-head"><strong>Same staged ' \
                    "tree as</strong> #{link}</p>#{stale}</section>"
            end
        end
    end
end
