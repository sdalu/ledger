# frozen_string_literal: true

require "ledger/grant"
require "ledger/hooks/git_commands"
require "ledger/hooks/grant_filing"
require "ledger/hooks/grant_pending"
require "ledger/hooks/grant_repo"
require "ledger/hooks/tool_input"

module Ledger
    module Hooks
        # The record hook's half of a push or a merge a standing grant let
        # through (GrantGate): after the command, the uses the gate left
        # (GrantPending) of that very command are filed with `allow
        # --used`, through bin/ledger, when the command went through: a
        # push when its remote-tracking ref reached the commit the gate
        # saw at HEAD, a merge when the branch tip is in HEAD. A command
        # that failed, or any other command, files nothing, and what was
        # left is forgotten.
        module GrantRecord
            module_function

            # Files what the session ID left for COMMAND; -> why a use could
            # not be filed, nil when all were or none was due.
            def settle(id, command)
                return unless EditRecord::BARE.match?(id)

                failed = GrantPending.take(id).filter_map do |line|
                    file(line) if line["command"] == command
                end
                failed.join("; ") unless failed.empty?
            end

            # ANSWER of the record hook, with WHY a use was not filed on
            # stderr, a non-blocking error (exit 1).
            def report(answer, why)
                return answer unless why

                answer.with(err: why, status: 1)
            end

            # What is said of the use of the standing grant a commit of the
            # command made once the commits landed on LANDING (a piece of
            # a ledger): filed, or why not; nothing when the commit was
            # under a word, or no commit at all.
            def committed(landing, commits, payload)
                return unless ran_commit?(payload) && under_grant?(landing)

                piece = "P#{landing.piece[:n]}"
                why = GrantFiling.one(landing.ledger.address, "commit",
                                      [piece], commits)
                "; #{why || "filed as a use of the standing grant"}"
            end

            def ran_commit?(payload)
                command = ToolInput.text(payload, "command")
                GitCommands.in(command).any? { it.action == "commit" }
            end

            # Whether the piece awaited commit while a grant covered it: no
            # word was given on it, as a word takes the await off.
            def under_grant?(landing)
                ledger = landing.ledger
                Grant.covering(ledger.snapshot, "commit") &&
                    ledger.derive.awaits(landing.piece)
                          .any? { it.first == "commit" }
            end

            def file(line)
                return unless went?(line) && !line["refs"].empty?

                GrantFiling.one(line["address"], line["action"],
                                line["pieces"], line["refs"])
            end

            # Whether the command LINE was left for went through.
            def went?(line)
                dir = line["dir"]
                if line["action"] == "push"
                    GrantRepo.git(dir, "rev-parse", line["ref"]) == line["sha"]
                else
                    !GrantRepo.git(dir, "merge-base", "--is-ancestor",
                                   line["tip"], "HEAD").nil?
                end
            end
        end
    end
end
