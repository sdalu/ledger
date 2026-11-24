# frozen_string_literal: true

require_relative "diff_files"
require_relative "reading"
require_relative "text"

module LedgerViewer
    module Render
        # The staged diff a piece awaiting its commit word would commit,
        # as the journal holds it (`piece --diff`): drawn inline when it
        # changes THRESHOLD lines or fewer, else as a summary of its files
        # (path, +/- counts, what the piece's scope says of it) each a
        # closed fold holding its diff. Drawn from the journal only: it
        # never runs git. "" for a piece that awaits no commit or holds no
        # diff.
        class CommitDiff
            # The most lines (added + removed) drawn inline.
            THRESHOLD = 60

            def initialize(scope) = @scope = scope

            def html(piece)
                diff = piece["diff"]
                return "" unless diff && commit?(piece)

                files = DiffFiles.of(diff["text"])
                parts = [head(diff, files), cut(diff), stale(diff),
                         body(files, piece)]
                %(<section class="commit-diff" aria-label="Staged diff">) \
                    "#{parts.join}</section>"
            end

            private

            def commit?(piece)
                Reading.words(piece).any? { it.first == "commit" }
            end

            def body(files, piece)
                return summary(files, piece) if
                    files.sum { it.added + it.removed } > THRESHOLD

                files.map { inline(it) }.join
            end

            def head(diff, files)
                at = Text.minute(diff["at"])
                noun = files.size == 1 ? "file" : "files"
                '<p class="commit-diff-head"><strong>Staged diff:</strong> ' \
                    "#{files.size} #{noun}, #{counts(files)}, " \
                    "captured #{Text.escape(at)}</p>"
            end

            # A cut diff says so.
            def cut(diff)
                return "" unless diff["size"] > diff["text"].bytesize

                kib = (diff["size"] / 1024.0).ceil
                note("Cut: the diff is #{kib} KiB, only the first " \
                     "#{diff["text"].bytesize / 1024} KiB are kept.")
            end

            # A diff whose tree is not the one the gate last passed says so.
            def stale(diff)
                stamped = diff["stamped"]
                return "" if stamped.nil? || stamped == diff["tree"]

                note("The gate last passed for another tree " \
                     "(#{stamped[0, 7]}) than this diff " \
                     "(#{diff["tree"][0, 7]}): the index changed since, or " \
                     "the gate has not run on it.")
            end

            def note(text)
                %(<p class="commit-diff-note">#{Text.escape(text)}</p>)
            end

            def inline(file)
                %(<div class="diff-file"><p class="diff-path">) \
                    "#{path(file)} #{counts(file)}</p>#{lines(file)}</div>"
            end

            def summary(files, piece)
                items = files.map { fold(it, piece) }.join
                %(<ul class="diff-files">#{items}</ul>)
            end

            def fold(file, piece)
                %(<li><details class="diff-file"><summary>) \
                    "#{path(file)} #{counts(file)}#{what(file, piece)}" \
                    "</summary>#{lines(file)}</details></li>"
            end

            def path(file)
                %(<code class="diff-name">#{Text.escape(file.path)}</code>)
            end

            # The +/- counts of one file (binary, said so) or of a list.
            def counts(file)
                return '<span class="diff-binary">binary</span>' if
                    file.is_a?(DiffFiles::Changed) && file.binary

                list = Array(file)
                %(<span class="add">+#{list.sum(&:added)}</span> ) +
                    %(<span class="del">&minus;#{list.sum(&:removed)}</span>)
            end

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
