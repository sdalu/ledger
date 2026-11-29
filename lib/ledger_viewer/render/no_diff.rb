# frozen_string_literal: true

require "pathname"

require_relative "text"

module LedgerViewer
    module Render
        # The section a piece awaiting its commit word draws when the
        # journal holds no diff for it: nothing to review, and why. Drawn
        # from the filesystem alone, it never runs git.
        module NoDiff
            module_function

            # PLACE: the directory of the ledger's address; nil when
            # unknown, taken as a git working tree.
            def html(place)
                '<section class="commit-diff is-none" aria-label="No staged ' \
                    'diff"><p class="commit-diff-head"><strong>No staged ' \
                    "diff:</strong> #{Text.escape(reason(place))}</p></section>"
            end

            def reason(place)
                if tree?(place)
                    return "nothing was captured: the session has not run " \
                           "piece --diff with the change staged."
                end

                "no git working tree at #{place}: nothing can be captured " \
                    "there; piece --diff PATH names a worktree."
            end

            # A git working tree holds PLACE: a `.git` is in it or above
            # it (a file, in a linked worktree), on the same filesystem,
            # as git looks.
            def tree?(place)
                return true if place.nil?

                start = Pathname(place)
                start.ascend.take_while { same_device?(start, it) }
                     .any? { it.join(".git").exist? }
            end

            def same_device?(first, second)
                first.stat.dev == second.stat.dev
            rescue SystemCallError
                false
            end
        end
    end
end
