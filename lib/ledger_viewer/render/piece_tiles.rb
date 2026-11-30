# frozen_string_literal: true

require_relative "tiles"

module LedgerViewer
    module Render
        # The tiles of a card, and a piece's before/after: the pair as one
        # tile of two sides, before left; a side placed alone as a tile
        # of its own, under its word.
        class PieceTiles < Tiles
            # {"before" => name, "after" => name}, a side perhaps missing,
            # as one tile under LABEL.
            def roles(names, label)
                before, after = names.values_at("before", "after")
                gone = [before, after].compact.reject { @files.key?(it) }
                return Part.new(label, gone.map { absent(it) }.join, false) if
                    gone.any?
                return sides(before, after, label) if before && after

                one(label, before || after, before ? "Before" : "After")
            end

            private

            # A piece's one picture, under WORD (Before or After): its
            # thumbnail, and for a text one its full copy for the pane.
            def one(label, name, word)
                text = "#{label} (#{word.downcase})"
                kind = kind(name)
                thumb, full = side_picture(name, kind, text)
                inner = thumb + %(<span class="side-name">#{word}</span>)
                tile(name, button(name, kind, inner, text), full)
            end
        end
    end
end
