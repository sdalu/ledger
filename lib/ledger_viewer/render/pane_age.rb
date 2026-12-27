# frozen_string_literal: true

require_relative "age"
require_relative "text"

module LedgerViewer
    module Render
        # How long an item has waited on the user, in a pane's header:
        # "waiting 3 h, since 14:02" for a question to answer or a piece
        # owed a word. The age is bracketed (Age), so the pane's fragment
        # marks it as the pages do.
        module PaneAge
            module_function

            # The line for `node` of `reading`, its row `row`; "" when
            # nothing waits on the user here.
            def line(reading, node, row)
                since = since(reading, node, row).to_s
                return "" if since.empty?

                "waiting #{Age.of(Ledger::Text.waited(since))}, " \
                    "since #{Text.minute(since)}"
            end

            def since(reading, node, row)
                waiting = reading.waiting_on_you.any? { it["id"] == node.id }
                return unless waiting

                if node.kind == :question
                    reading.asked[node.id]
                else
                    reading.word_since(row)
                end
            end
        end
    end
end
