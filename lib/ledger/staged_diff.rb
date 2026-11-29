# frozen_string_literal: true

require "open3"

require "ledger"
require "ledger/gate_stamp"

module Ledger
    # What a piece awaiting its commit word would commit: the staged
    # diff of the ledger's project, read by the ledger tool when the
    # word is asked for or refreshed, never by a hook or the viewer.
    #
    #     got = Ledger::StagedDiff.capture(place)  # nil: nothing staged
    #     Ledger::StagedDiff.worktree(place, path)  # path, or refused
    #     got.tree, got.repo, got.place, got.branch, got.diff, got.size,
    #     got.cut?
    module StagedDiff
        # The longest diff kept, in bytes; a longer one is cut after the
        # last whole line within it.
        CAP = 512 * 1024

        Capture = Data.define(:tree, :repo, :place, :branch, :diff,
                              :size) do
            def cut? = size > diff.bytesize
        end

        module_function

        # The Capture of the index of the git working tree at PLACE; nil
        # when nothing is staged. Refused when PLACE is no working tree
        # or git cannot write a tree (unmerged paths).
        def capture(place)
            repo = GateStamp.repo_id(place)
            tree = GateStamp.tree(place) or
                raise Refused, "git cannot write a tree of the index in " \
                               "#{place} (unmerged paths?)"
            text = staged(place)
            return if text.empty?

            Capture.new(tree:, repo:, place: GateStamp.toplevel(place),
                        branch: branch(place), diff: kept(text),
                        size: text.bytesize)
        end

        # The branch checked out at PLACE; nil on a detached HEAD.
        def branch(place)
            out, _, status = Open3.capture3(
                "git", "-C", place, "symbolic-ref", "--short", "-q", "HEAD"
            )
            out.strip.then { it if status.success? && !it.empty? }
        end

        # PATH when it is a working tree of the repository PLACE is in
        # (the main checkout or one of its `git worktree`s); refused
        # otherwise, since a diff from another repository would show
        # changes this commit word does not cover.
        def worktree(place, path)
            return path if common_dir(path) == common_dir(place)

            raise Refused, "#{path} is no working tree of the repository " \
                           "of #{place}"
        end

        def common_dir(place)
            out, _, status = Open3.capture3(
                "git", "-C", place, "rev-parse", "--path-format=absolute",
                "--git-common-dir"
            )
            raise Refused, "#{place} is not a git working tree" unless
                status.success?

            File.realpath(out.strip)
        end

        def staged(place)
            out, err, status = Open3.capture3(
                "git", "-C", place, "diff", "--cached", "--no-color",
                "--no-ext-diff", binmode: true
            )
            raise Refused, "git diff --cached: #{err.strip}" unless
                status.success?

            out
        end

        # TEXT, as UTF-8, cut after its last whole line within CAP.
        def kept(text)
            if text.bytesize > CAP
                line = text.rindex("\n".b, CAP - 1)
                text = text.byteslice(0, line ? line + 1 : CAP)
            end
            text.force_encoding(Encoding::UTF_8).scrub
        end
    end
end
