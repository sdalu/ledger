# frozen_string_literal: true

require "open3"

require "ledger"
require "ledger/gate_stamp"

module Ledger
    module Hooks
        # What the standing grant's conditions (GrantGate) ask of the
        # repository and of the ledger: git's answers, whether a tree
        # carries a green gate stamp, and which verified piece records a
        # commit.
        module GrantRepo
            module_function

            # The output of `git -C DIR ARGS` without its last line break;
            # nil when git fails or DIR is no directory.
            def git(dir, *)
                return unless File.directory?(dir)

                out, _, status = Open3.capture3("git", "-C", dir, *)
                status.success? ? out.chomp : nil
            rescue SystemCallError
                nil
            end

            def lines(dir, *) = git(dir, *)&.lines(chomp: true)

            # Whether TREE carries a green gate stamp for the repository
            # at DIR.
            def stamped?(dir, tree)
                GateStamp.stamped?(dir, tree)
            rescue Refused
                false
            end

            # The tree of the git index at DIR as it stands.
            def staged(dir) = GateStamp.tree(dir)

            # The verified pieces of LEDGER (rows).
            def verified(ledger)
                ledger.derive.pieces.select { it[:status] == "verified" }
            end

            # The verified pieces of LEDGER that record the commit SHA:
            # one holds it in full or by a prefix of 7 characters or more.
            def holders(ledger, sha)
                verified(ledger).select do |piece|
                    ledger.derive.commits(piece).any? { held?(it, sha) }
                end
            end

            def held?(held, sha)
                short = [held.size, sha.size].min
                short >= 7 && held[0, short] == sha[0, short]
            end

            # The pieces of LEDGER named P<n>, once each, that record any
            # of SHAS.
            def pieces_of(ledger, shas)
                shas.flat_map { holders(ledger, it) }.uniq
                    .map { "P#{it[:n]}" }
            end

            def short(sha) = sha[0, 7]
        end
    end
end
