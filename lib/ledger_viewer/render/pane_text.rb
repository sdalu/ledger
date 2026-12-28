# frozen_string_literal: true

require_relative "item_code"
require_relative "text"

module LedgerViewer
    module Render
        # The words of a pane, escaped, with each code of an item of the
        # ledger (P24, O4, U90) made the item's code, the link the rows
        # carry, so that a reference in a refusal, an outcome or a case
        # leads to the item it names.
        class PaneText
            # `scope` is the pane's Scope, which knows the items.
            def initialize(scope) = @scope = scope

            # `text` escaped, its known codes as links.
            def html(text)
                Text.escape(text).gsub(ItemCode::IN_TEXT) do
                    code = Regexp.last_match(1)
                    @scope.known_code(code) || code
                end
            end

            # The code of the item `code`, a link that selects it.
            def link(code) = @scope.code(code)
        end
    end
end
