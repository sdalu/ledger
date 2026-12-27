# frozen_string_literal: true

require_relative "pane_withdraw"

module LedgerViewer
    module Render
        # What the forms of a pane (PaneForms, PaneTreeForm) draw with: one
        # of the pane's partials with the ledger, the token and the item
        # its locals always carry, `withdraw` (draws the control of an
        # entry sent and not filed), and the entries sent about the item
        # that no session has taken.
        module PaneDraw
            private

            def draw(name, **locals)
                @views.render("ledger/#{name}", @scope,
                              { lid: @ids[:lid], token: @ids[:token],
                                id: @node.id, withdraw: drawer }
                                  .merge(locals), verbatim: true)
            end

            def drawer
                ids = @ids.slice(:lid, :token)
                PaneWithdraw.new(@views, @scope, item: @node.id, **ids)
                            .method(:html)
            end

            def pending = @ids[:entries].reject(&:taken)
        end
    end
end
