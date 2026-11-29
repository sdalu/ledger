# frozen_string_literal: true

require_relative "text"

module LedgerViewer
    module Render
        # The lines of one file's diff as coloured rows, for CommitDiff.
        module DiffRows
            private

            def lines(file)
                rows = file.text.lines(chomp: true).map { line(it) }.join
                %(<pre class="diff-text"><code>#{rows}</code></pre>)
            end

            def line(text)
                kind = kind(text)
                %(<span class="diff-line#{" is-#{kind}" if kind}">) +
                    "#{Text.escape(text)}</span>"
            end

            def kind(text)
                if text.start_with?("+") && !text.start_with?("+++")
                    "add"
                elsif text.start_with?("-") && !text.start_with?("---")
                    "del"
                elsif text.start_with?("@@")
                    "hunk"
                end
            end
        end
    end
end
