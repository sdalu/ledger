# frozen_string_literal: true

require "ledger/hooks/grant_args"
require "ledger/hooks/grant_repo"
require "ledger/hooks/push_word"

module Ledger
    module Hooks
        # A push under the standing grant (GrantGate): it names the
        # branch's tracked remote and branch, or none; it is not forced;
        # and every commit it publishes, those of the remote-tracking
        # branch up to HEAD, is recorded on a verified piece of the
        # ledger. The remote-tracking branch is as the last fetch left it.
        module GrantPush
            module_function

            # -> the [pieces, commits, proof] the push publishes (the
            # commits short, the pieces P<n>, what shows it went through:
            # the remote-tracking ref reaching HEAD), or why it is not
            # covered.
            def call(ledger, call, dir)
                return "the push is forced" if GrantArgs.forced?(call.args)

                operands, why = GrantArgs.parse(call.args, GrantArgs::PUSH)
                return why if why

                target = tracked(dir, operands) or
                    return untracked(operands)
                publishing(ledger, dir, target)
            end

            # `REMOTE/BRANCH` the push goes to; nil when the words name
            # another remote or branch than the branch's tracked ones.
            def tracked(dir, operands)
                branch = GrantRepo.git(dir, "branch", "--show-current").to_s
                remote = config(dir, "branch.#{branch}.remote")
                up = config(dir, "branch.#{branch}.merge")
                     .delete_prefix("refs/heads/")
                return if [branch, remote, up].any?(&:empty?)

                "#{remote}/#{up}" if named?(dir, operands, branch, remote, up)
            end

            def config(dir, key)
                GrantRepo.git(dir, "config", "--get", key).to_s
            end

            def named?(dir, operands, branch, remote, up)
                return false unless operands.size <= 2 && up == branch
                return PushWord.remote(dir, []) == remote if operands.empty?

                operands.first == remote &&
                    (operands[1].nil? || operands[1] == branch)
            end

            def untracked(_operands)
                "the push does not name the branch's tracked remote and " \
                    "branch (or none)"
            end

            def publishing(ledger, dir, target)
                base = GrantRepo.git(dir, "rev-parse", "--verify", "-q",
                                     "refs/remotes/#{target}") or
                    return "#{target} is unknown here: its commits cannot " \
                           "be listed"
                commits = GrantRepo.lines(dir, "rev-list", "#{base}..HEAD") or
                    return "the commits of #{target}..HEAD cannot be listed"
                lost = commits.reject { GrantRepo.holders(ledger, it).any? }
                return lost_text(lost, target) unless lost.empty?

                [GrantRepo.pieces_of(ledger, commits),
                 commits.map { GrantRepo.short(it) }, pushed(dir, target)]
            end

            # What shows the push went through: its remote-tracking ref
            # reaches the HEAD it was decided at.
            def pushed(dir, target)
                { "dir" => dir, "ref" => "refs/remotes/#{target}",
                  "sha" => GrantRepo.git(dir, "rev-parse", "HEAD") }
            end

            def lost_text(lost, target)
                "#{lost.size} commit(s) of #{target}..HEAD are recorded on " \
                    "no verified piece: #{lost.map { GrantRepo.short(it) }
                                              .join(", ")}"
            end
        end
    end
end
