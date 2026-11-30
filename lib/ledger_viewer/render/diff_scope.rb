# frozen_string_literal: true

require_relative "text"

module LedgerViewer
    module Render
        # What a piece's scope text says of a file, for a summary's folds.
        module DiffScope
            private

            # The span saying what the piece's scope says of the file;
            # "" when no part of it names the path.
            def what(file, piece)
                said = said(file, piece)
                return "" if said.empty?

                %(<span class="diff-what">#{Text.escape(said)}</span>)
            end

            # The part of the scope text that names the file's path.
            def said(file, piece)
                piece.fetch("scope", []).each do |row|
                    part = row["text"].to_s.split(/[;\n]|\.\s/)
                                      .find { it.include?(file.path) }
                    return Text.strip(part) if part
                end
                ""
            end
        end
    end
end
