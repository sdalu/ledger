# frozen_string_literal: true

require_relative "text"

module LedgerViewer
    module Render
        # The lines of one file's diff as coloured rows, for CommitDiff.
        module DiffRows
            # The header lines of a diff, which the path line above says.
            HEADER = Regexp.union(
                ["diff --git ", "index ", "--- ", "+++ ", "new file mode",
                 "deleted file mode", "similarity index", "rename from ",
                 "rename to "].map { /\A#{Regexp.escape(it)}/ }
            )

            private

            def lines(file)
                rows = shown(file.text).map { line(it) }.join
                %(<pre class="diff-text"><code>#{rows}</code></pre>)
            end

            # The lines of TEXT, the header lines before the first hunk
            # dropped: one inside a hunk is content.
            def shown(text)
                lines = text.lines(chomp: true)
                at = lines.index { it.start_with?("@@") } || lines.size
                lines.reject.with_index { |l, i| i < at && l.match?(HEADER) }
            end

            # The Open all control at the head of a summary; the page's
            # script gives it its label and its work.
            def tools
                '<p class="diff-tools"><button type="button" ' \
                    'class="diff-toggle">Open all</button></p>'
            end

            def line(text)
                kind = kind(text)
                %(<span class="diff-line#{" is-#{kind}" if kind}">) +
                    "#{Text.escape(text)}</span>"
            end

            def kind(text)
                if text.start_with?("+")
                    "add"
                elsif text.start_with?("-")
                    "del"
                elsif text.start_with?("@@")
                    "hunk"
                end
            end
        end
    end
end
