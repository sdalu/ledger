# frozen_string_literal: true

require_relative "text"

module LedgerViewer
    module Render
        # The words of a pane, escaped, with each code of an item of the
        # ledger (P24, O4, U90) made a link that selects it: the same
        # link the rows carry, so that a reference in a refusal, an
        # outcome or a case leads to the item it names.
        class PaneText
            CODE = /\b([GPOUZ][1-9]\d*)\b/

            # `known` answers whether a code is an item of the tree.
            def initialize(known) = @known = known

            # `text` escaped, its known codes as links.
            def html(text)
                Text.escape(text).gsub(CODE) do
                    code = Regexp.last_match(1)
                    @known.call(code) ? link(code) : code
                end
            end

            def link(code)
                %(<a href="#outline/#{code}" data-pick="#{code}">#{code}</a>)
            end
        end
    end
end
