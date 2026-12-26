# frozen_string_literal: true

module LedgerViewer
    module Render
        # What the forms of a pane (PaneForms, PaneTreeForm) draw with: one
        # of the pane's partials with the ledger, the token and the item
        # its locals always carry, and the entries sent about the item that
        # no session has taken.
        module PaneDraw
            private

            def draw(name, **locals)
                @views.render("ledger/#{name}", @scope,
                              { lid: @ids[:lid], token: @ids[:token],
                                id: @node.id }.merge(locals), verbatim: true)
            end

            def pending = @ids[:entries].reject(&:taken)
        end
    end
end
