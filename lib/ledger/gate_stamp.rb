# frozen_string_literal: true

require "digest"
require "open3"

require "ledger"

module Ledger
    # What the gate said about a tree: the verdict `bin/gate-run.sh`
    # files for the tree it ran on, under the gate and the environment
    # (its header says how each is keyed), in
    # <git common dir>/gate/verdicts. The pre-commit check (Githook)
    # passes a commit whose staged tree has a green verdict; nothing
    # here writes one, the gate does.
    #
    #     tree = Ledger::GateStamp.tree(repo)
    #     Ledger::GateStamp.stamped?(repo, tree)
    #     Ledger::GateStamp.verdict(repo, tree)   # [green?, gate-run's line]
    module GateStamp
        GATE_RUN = File.expand_path("../../bin/gate-run.sh", __dir__)

        module_function

        # The tree id of REPO's index as it stands; nil when git cannot
        # write one (unmerged paths, not a repository).
        def tree(repo)
            out, _, status = Open3.capture3("git", "-C", repo, "write-tree")
            id = out.strip
            id if status.success? && id.match?(/\A\h{40,64}\z/)
        end

        # The repository's identity in the journal: the digest of its
        # common git directory's real path, so that every worktree of one
        # repository has one id: a tree id names the same content
        # wherever the gate tested it.
        def repo_id(repo)
            Digest::SHA256.hexdigest(common_dir(repo))[0, 16]
        end

        # The real path of the git directory REPO's worktrees share.
        def common_dir(repo)
            out, _, status = Open3.capture3("git", "-C", repo, "rev-parse",
                                            "--path-format=absolute",
                                            "--git-common-dir")
            raise Refused, "#{repo} is not a git working tree" unless
                status.success?

            File.realpath(out.strip)
        end

        # The real path of the top directory of the working tree REPO is
        # in.
        def toplevel(repo)
            out, _, status = Open3.capture3("git", "-C", repo, "rev-parse",
                                            "--show-toplevel")
            raise Refused, "#{repo} is not a git working tree" unless
                status.success?

            File.realpath(out.strip)
        end

        # Whether TREE has a green full run of REPO's gate (the tree's
        # own .gate) in this environment: `gate-run.sh require` run in
        # REPO, so that the gate and the environment key are read by the
        # script that wrote the verdict.
        def stamped?(repo, tree) = verdict(repo, tree).first

        # [green?, the line gate-run printed] for TREE in REPO; a tree
        # of nil, or a REPO that is no directory, is not green.
        def verdict(repo, tree)
            return [false, "no tree"] if tree.nil?

            out, status = Open3.capture2e(native_env, GATE_RUN, "require",
                                          tree, chdir: repo)
            [status.success?, out.strip]
        rescue SystemCallError => e
            [false, e.message]
        end

        # PATH without the Linux-compat entries: a hook runs on that side,
        # where git, uname and ruby are other builds, so gate-run there
        # would key another environment and refuse every green tree.
        def native_env
            path = ENV.fetch("PATH", "").split(":")
                      .reject { it.start_with?("/compat/") }
            { "PATH" => path.join(":") }
        end

        # The tree of the last green full run filed for the repository
        # of the working tree PLACE, whatever its gate and environment;
        # nil when there is none or PLACE is gone. The viewer's way to a
        # verdict: it does not ask what the gate would say now.
        def last_green(place)
            path = File.join(common_dir(place), "gate", "verdicts")
            rows = File.readlines(path, chomp: true).map(&:split)
            rows.reverse_each.find { it[3] == "green" }&.first
        rescue SystemCallError, Refused
            nil
        end
    end
end
