# frozen_string_literal: true

module LedgerViewer
    module Render
        # The files of a `git diff` text: each one's path, its text from
        # `diff --git` on, its added and removed lines and whether git
        # called it binary.
        module DiffFiles
            Changed = Data.define(:path, :text, :added, :removed, :binary)

            HEAD = %r{^diff --git a/.* b/(?<path>.*)$}
            BINARY = /^(Binary files .* differ|GIT binary patch)$/

            module_function

            # The files of TEXT, in its order.
            def of(text)
                text.to_s.split(/^(?=diff --git )/).filter_map do |chunk|
                    path = HEAD.match(chunk)&.[](:path) or next
                    lines = chunk.lines
                    Changed.new(path:, text: chunk, added: count(lines, "+"),
                                removed: count(lines, "-"),
                                binary: chunk.match?(BINARY))
                end
            end

            # The lines of a hunk that start with MARK.
            def count(lines, mark)
                body = lines.drop_while { !it.start_with?("@@") }
                body.count { it.start_with?(mark) }
            end
        end
    end
end
