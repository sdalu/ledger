# frozen_string_literal: true

require_relative "diff_groups"
require_relative "text"

module LedgerViewer
    module Render
        # A summary diff for CommitDiff: the commit scope text once, then
        # the files as closed folds, grouped by directory.
        module DiffList
            private

            def summary(files, piece)
                paths = files.map(&:path)
                items = DiffGroups.of(files).map { group(it, piece, paths) }
                "#{scope_block(piece)}#{tools}" \
                    "<ul class=\"diff-files\">#{items.join}</ul>"
            end

            # A directory holding several files heads its own list; a lone
            # file is a row at the top level, its full path shown.
            def group(group, piece, paths)
                rows = group.files.map do |file, shown|
                    fold(file, shown, piece, paths)
                end
                return rows.join if group.dir.empty?

                '<li class="diff-group"><p class="diff-dir">' \
                    "<code>#{Text.escape(group.dir)}</code></p>" \
                    "<ul class=\"diff-files\">#{rows.join}</ul></li>"
            end

            def fold(file, shown, piece, paths)
                %(<li><details class="diff-file"><summary>) \
                    "#{path(file, shown)} #{counts(file)}" \
                    "#{what(file, piece, paths)}" \
                    "</summary>#{lines(file)}</details></li>"
            end
        end
    end
end
