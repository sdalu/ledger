# frozen_string_literal: true

require_relative "text"

module LedgerViewer
    module Render
        # Where a captured diff was read, for the diff's head: " from
        # PATH on BRANCH", the checkout and its branch the capture held.
        # Empty for a row captured before they were kept, and no branch
        # is named for a capture on a detached HEAD.
        module DiffOrigin
            module_function

            # DIFF: the piece's `diff` object, string keys.
            def html(diff)
                place, branch = diff.values_at("place", "branch")
                return "" unless place

                said = " from #{code("diff-place", place)}"
                branch ? "#{said} on #{code("diff-branch", branch)}" : said
            end

            def code(css, text)
                %(<code class="#{css}">#{Text.escape(text)}</code>)
            end
        end
    end
end
