# frozen_string_literal: true

require_relative "helpers"
require_relative "text"

module LedgerViewer
    module Render
        # What the user wrote with an answer, echoed on its receipt: the
        # comment under the choice, drawn as Markdown, then the comment on
        # each option or item.
        class ReceiptSaid
            def initialize(scope, blocks)
                @scope = scope
                @blocks = blocks
            end

            # Nothing for an answer that picked nothing: what it says is a
            # comment on the question, not on a choice.
            def html(last)
                chosen = Helpers.filled?(last["choice"]) ||
                         Helpers.filled?(last["picks"])
                return "" unless chosen

                "#{text(last)}#{notes(last)}"
            end

            private

            def text(last)
                text = Text.strip(last["text"])
                return "" if text.empty?

                @scope.partial("ledger/said", html: @blocks.html(text))
            end

            def notes(last)
                (last["notes"] || {}).map do |option, note|
                    "<div class=\"said\">on #{Text.escape(option)}: " \
                        "#{@scope.inline(note)}</div>"
                end.join
            end
        end
    end
end
