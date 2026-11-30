# frozen_string_literal: true

module LedgerViewer
    module Render
        # The files of a staged diff as a summary lists them: those of one
        # top-level directory held together when two or more changed, the
        # group named by the directory all its files share, and groups and
        # lone files alike ordered by their changed lines, largest first.
        module DiffGroups
            # DIR: the shared directory, "dir/" ("" for a lone file);
            # FILES: [[file, path shown]]; LINES: added plus removed.
            Group = Data.define(:dir, :files, :lines)

            module_function

            def of(files)
                groups = files.group_by { top(it) }.flat_map do |top, same|
                    top && same.size > 1 ? [group(same)] : same.map { lone(it) }
                end
                groups.sort_by { [-it.lines, it.files.first.last] }
            end

            # The first directory of the path; nil for a file at the root.
            def top(file)
                file.path.include?("/") ? file.path.split("/").first : nil
            end

            def lone(file) = Group.new("", [[file, file.path]], lines(file))

            def group(files)
                dir = shared(files)
                rows = files.sort_by { [-lines(it), it.path] }
                            .map { [it, it.path.delete_prefix(dir)] }
                Group.new(dir, rows, files.sum { lines(it) })
            end

            # The directory, with its slash, that every path starts with.
            def shared(files)
                dirs = files.map { File.dirname(it.path).split("/") }
                columns = dirs.first.zip(*dirs.drop(1))
                same = columns.take_while { |names| names.uniq.size == 1 }
                "#{same.map(&:first).join("/")}/"
            end

            def lines(file) = file.added + file.removed
        end
    end
end
