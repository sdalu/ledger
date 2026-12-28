# frozen_string_literal: true

require "ledger/grant"
require "ledger/hooks/grant_args"
require "ledger/hooks/grant_push"
require "ledger/hooks/grant_repo"
require "ledger/hooks/push_word"

module Ledger
    module Hooks
        # What a live standing grant (Grant) lets the word-gate hook pass
        # when no word was given: a commit, a push or a merge, each under
        # conditions of its own. Anything else is no business of the grant.
        #
        # - commit: some piece of the ledger is verified, awaits commit and
        #   holds no commit yet, and the staged tree carries a green gate
        #   stamp. Only the staged tree is covered: no `-a`, `-i`, no path,
        #   no `--amend`.
        # - push: GrantPush.
        # - merge: every commit of HEAD..BRANCH is recorded on a verified
        #   piece, or the branch's tip tree carries a green gate stamp. A
        #   fast-forward lands exactly that tree; what a merge commit would
        #   land is not known before, so no stamp is asked of it.
        #
        # `--no-commit` is no option the grant covers: a merge under it
        # must land a commit, so that the tree it lands is the gated one.
        # A merge the user's words let through is released by GrantMerge.
        #
        # A grant that holds is the only thing read; nothing is written
        # here (WordGate files the use).
        module GrantGate
            # What a grant let through: the LEDGER whose grant it used, the
            # ACTION, the P<n> pieces and the short commit ids it names,
            # and the PROOF the record hook looks for to know the command
            # went through (GrantPending).
            Use = Data.define(:ledger, :action, :pieces, :refs, :proof)

            module_function

            # WHY a call is refused by the user's words, unless a standing
            # grant of FOUND lets CALL through, which is then added to USES.
            def pass(found, call, dir, uses, why)
                verdict = decide(found, call, dir)
                return why unless verdict
                if verdict.is_a?(String)
                    return "#{why}; the standing grant does not cover it: " \
                           "#{verdict}"
                end

                uses << verdict
                nil
            end

            # -> nil when no live grant of FOUND covers CALL's action;
            # else the Use of the first ledger that lets it through, or
            # why none does.
            def decide(found, call, dir)
                covering = found.select do |ledger|
                    Grant.covering(ledger.snapshot, call.action)
                end
                return if covering.empty?

                tried = covering.map { judge(it, call, dir) }
                tried.find { it.is_a?(Use) } || tried.join("; ")
            end

            def judge(ledger, call, dir)
                case call.action
                when "commit" then commit(ledger, call, dir)
                when "merge" then merge(ledger, call, dir)
                else pushing(ledger, call, dir)
                end
            end

            def commit(ledger, call, dir)
                operands, why = GrantArgs.parse(call.args, GrantArgs::COMMIT)
                return why if why
                return "a path commits more than the staged tree" if
                    operands.any?

                staged(ledger, dir)
            end

            def staged(ledger, dir)
                piece = awaiting(ledger)
                unless piece
                    return "no verified piece of #{ledger.address} awaits " \
                           "commit with no commit yet"
                end
                return "the staged tree has no gate stamp" unless
                    GrantRepo.stamped?(dir, GrantRepo.staged(dir))

                Use.new(ledger:, action: "commit", pieces: ["P#{piece[:n]}"],
                        refs: [], proof: {})
            end

            # The first verified piece awaiting commit that holds none.
            def awaiting(ledger)
                GrantRepo.verified(ledger).find do |piece|
                    ledger.derive.awaits(piece).any? { it.first == "commit" } &&
                        ledger.derive.commits(piece).empty?
                end
            end

            def pushing(ledger, call, dir)
                done = GrantPush.call(ledger, call, dir)
                return done if done.is_a?(String)

                Use.new(ledger:, action: "push", pieces: done[0], refs: done[1],
                        proof: done[2])
            end

            def merge(ledger, call, dir)
                operands, why = GrantArgs.parse(call.args, GrantArgs::MERGE)
                why ||= "name one branch to merge" unless operands.one?
                return why if why

                landing(ledger, dir, operands.first)
            end

            def landing(ledger, dir, branch)
                commits = GrantRepo.lines(dir, "rev-list", "HEAD..#{branch}") or
                    return "the commits of HEAD..#{branch} cannot be listed"
                return "HEAD..#{branch} holds nothing to land" if commits.empty?

                lost = commits.reject { GrantRepo.holders(ledger, it).any? }
                proof = merged(dir, branch)
                return held(ledger, commits, proof) if lost.empty?
                return stamped(ledger, commits, proof) if
                    GrantRepo.stamped?(dir, tip(dir, branch))

                unrecorded(lost, branch)
            end

            def unrecorded(lost, branch)
                "#{lost.size} commit(s) of HEAD..#{branch} are recorded on " \
                    "no verified piece and the tip tree of #{branch} has " \
                    "no gate stamp"
            end

            # What shows the merge went through: the tip is in HEAD.
            def merged(dir, branch)
                tip = GrantRepo.git(dir, "rev-parse", branch)
                { "dir" => dir, "tip" => tip }
            end

            def tip(dir, branch)
                GrantRepo.git(dir, "rev-parse", "#{branch}^{tree}")
            end

            # Every commit is on a verified piece: they are what the use names.
            def held(ledger, commits, proof)
                Use.new(ledger:, action: "merge", proof:,
                        pieces: GrantRepo.pieces_of(ledger, commits),
                        refs: commits.map { GrantRepo.short(it) })
            end

            # The tip tree is stamped: the use names the tip, a commit
            # the pieces need not record.
            def stamped(ledger, commits, proof)
                Use.new(ledger:, action: "merge", pieces: [], proof:,
                        refs: [GrantRepo.short(commits.first)])
            end
        end
    end
end
