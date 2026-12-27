# frozen_string_literal: true

module LedgerViewer
    module Render
        # Why a noticed line or an ask is not offered a tree action of its
        # own kind (PaneTree), in the words SayTree refuses it in; nil when
        # it is offered.
        module PaneTreeWhy
            module_function

            # Keep, on `node` whose pane row is `row`: a line is kept once.
            def keep(node, row)
                why = row && row["kept_why"]
                "#{node.id} is already kept: #{why}" if why
            end

            # Acted on: an ask is acted on once its answer is filed.
            def acted_on(node, row)
                state = row && row["state"]
                return if %w[answered read].include?(state)

                "#{node.id} is #{state}: only an answered or read ask is " \
                    "acted on"
            end
        end
    end
end
