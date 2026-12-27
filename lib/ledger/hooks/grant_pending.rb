# frozen_string_literal: true

require "fileutils"
require "json"

require "ledger/hooks/edit_record"

module Ledger
    module Hooks
        # What the word-gate hook let through under a standing grant
        # (GrantGate) and the record hook files once the command has run
        # (GrantRecord): the one command's uses, kept in
        # `grant_uses/SESSION_ID` beside the journal file as JSON lines,
        # replaced by the next command that holds some. The gate writes
        # no ledger; this file is all it leaves.
        #
        # A line holds the command, the ledger's `address`, the `action`,
        # the `pieces` and `refs` the use names, and what proves the
        # command went through: `dir` and, for a push, the remote-tracking
        # ref and the commit the push brings it to; for a merge, the
        # branch tip that must be in HEAD.
        module GrantPending
            module_function

            NO_SESSION = "the use of the standing grant cannot be recorded " \
                         "without a session id"

            # Leaves the push and merge USES (GrantGate::Use) of COMMAND
            # for the session of PAYLOAD; -> why they cannot be left, nil
            # when they are or there are none.
            def leave(payload, command, uses)
                uses = uses.reject { it.proof.empty? }
                id = payload["session_id"].to_s
                return if uses.empty?
                return NO_SESSION unless EditRecord::BARE.match?(id)

                write(id, uses.map { JSON.generate(line(command, it)) })
            end

            # The LINES kept for the session ID; nil.
            def write(id, lines)
                FileUtils.mkdir_p(File.dirname(file(id)))
                File.write(file(id), lines.map { "#{it}\n" }.join)
                nil
            end

            # The lines kept for the session ID, which are forgotten.
            def take(id)
                path = file(id)
                return [] unless File.file?(path)

                File.readlines(path, chomp: true).map { JSON.parse(it) }
            ensure
                FileUtils.rm_f(path) if path
            end

            def line(command, use)
                { "command" => command, "address" => use.ledger.address,
                  "action" => use.action, "pieces" => use.pieces,
                  "refs" => use.refs, **use.proof }
            end

            def file(id)
                journal = ENV.fetch("LEDGER_JOURNAL") do
                    File.expand_path(EditRecord::DEFAULT)
                end
                File.join(File.dirname(journal), "grant_uses", id)
            end
        end
    end
end
