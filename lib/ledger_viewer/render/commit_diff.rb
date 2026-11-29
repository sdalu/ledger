# frozen_string_literal: true

require_relative "diff_files"
require_relative "diff_origin"
require_relative "diff_rows"
require_relative "no_diff"
require_relative "reading"
require_relative "text"

module LedgerViewer
    module Render
        # The staged diff a piece awaiting its commit word would commit,
        # as the journal holds it (`piece --diff`): drawn inline when it
        # changes THRESHOLD lines or fewer, else as a summary of its files
        # (path, +/- counts, what the piece's scope says of it) each a
        # closed fold holding its diff. Drawn from the journal only: it
        # never runs git. "" for a piece that awaits no commit; one that
        # awaits it with no diff held draws the section anyway, saying
        # why none is. `committed` draws the same diff on the record row
        # of a piece whose commits landed, labelled with their ids.
        class CommitDiff
            include DiffRows

            # The most lines (added + removed) drawn inline.
            THRESHOLD = 60

            # PLACE: the directory of the ledger's address, where a git
            # working tree is looked for when no diff is held.
            def initialize(scope, place = nil)
                @scope = scope
                @place = place
            end

            def html(piece)
                return "" unless commit?(piece)

                diff = piece["diff"] or return NoDiff.html(@place)

                draw(piece, diff, "Staged diff:", "Staged diff", stale(diff))
            end

            # The diff of a piece whose commits landed. The gate stamp
            # belongs to the staged tree only, so no staleness is said.
            def committed(piece)
                diff = piece["diff"]
                ids = piece.fetch("commits", [])
                return "" if diff.nil? || ids.empty?

                label = "Diff of #{ids.join(", ")}"
                draw(piece, diff, "#{label}:", label, "")
            end

            private

            def draw(piece, diff, title, aria, stale)
                files = DiffFiles.of(diff["text"])
                parts = [head(diff, files, title), cut(diff), stale,
                         body(files, piece)]
                label = Text.escape(aria)
                %(<section class="commit-diff" aria-label="#{label}">) \
                    "#{parts.join}</section>"
            end

            def commit?(piece)
                Reading.words(piece).any? { it.first == "commit" }
            end

            def body(files, piece)
                return summary(files, piece) if
                    files.sum { it.added + it.removed } > THRESHOLD

                files.map { inline(it) }.join
            end

            def head(diff, files, title)
                at = Text.minute(diff["at"])
                noun = files.size == 1 ? "file" : "files"
                '<p class="commit-diff-head"><strong>' \
                    "#{Text.escape(title)}</strong> #{files.size} #{noun}, " \
                    "#{counts(files)}, captured #{Text.escape(at)}" \
                    "#{DiffOrigin.html(diff)}</p>"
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
        end
    end
end
