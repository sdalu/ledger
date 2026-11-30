# frozen_string_literal: true

require_relative "text"

module LedgerViewer
    module Render
        # What a piece's scope says, for a summary: the commit scope text
        # once under its head, and a note on a row only where one part of
        # the scope names that file alone.
        module DiffScope
            private

            # The commit word's scope text, clamped to two lines until its
            # fold is opened; "" when the piece has none.
            def scope_block(piece)
                scope = piece.fetch("scope", [])
                rows = scope.select { it["word"] == "commit" }
                return "" if rows.empty?

                text = rows.map { "#{it["word"]} = #{it["text"]}" }.join("; ")
                '<details class="diff-scope"><summary><strong>Scope:' \
                    '</strong> <span class="diff-scope-text">' \
                    "#{Text.escape(text)}</span></summary></details>"
            end

            # The note on a row: the part of the scope naming this path
            # and no other staged path; "" when no part does.
            def what(file, piece, paths)
                said = said(file, piece, paths)
                return "" if said.empty?

                %(<span class="diff-what">#{Text.escape(said)}</span>)
            end

            def said(file, piece, paths)
                others = paths - [file.path]
                piece.fetch("scope", []).each do |row|
                    row["text"].to_s.split(/[;\n]|\.\s/).each do |part|
                        next unless names?(part, file.path)
                        next if others.any? { names?(part, it) }

                        return Text.strip(part)
                    end
                end
                ""
            end

            # Whether PART holds PATH whole: the path set off by a space,
            # a comma or a parenthesis, not the tail of a longer path.
            def names?(part, path)
                name = Regexp.escape(path)
                part.match?(/(?:\A|[\s,(])#{name}(?=\z|[\s,:)]|\.(?:\s|\z))/)
            end
        end
    end
end
