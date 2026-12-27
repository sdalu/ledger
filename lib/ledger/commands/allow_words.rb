# frozen_string_literal: true

require "json"

require "ledger/commands/answer"

module Ledger
    module Commands
        # The user's words behind an `allow` write (Allow): a message of
        # theirs in this session's transcript newer than the last grant
        # change, or the viewer entries taken (a revoke takes the
        # viewer's Revoke as well). Mixed into Allow.
        module AllowWords
            private

            # WHAT is "grant" or "revoke".
            def hear(change, ids, what)
                return heard!(since(change)) if ids.empty?

                entries(change, ids).zip(ids).each do |row, id|
                    words!(id, row, what)
                end
                take(change, ids)
            end

            # When the grant last changed (ms), 0 for never: the user's
            # words must come after. The filing of a use is no change.
            def since(change)
                journal.db[:events]
                       .where(ledger_id: change.ledger_id, command: "allow")
                       .exclude(id: change.event_id)
                       .exclude(Sequel.like(:argv, "%\"--used\"%"))
                       .max(:at) || 0
            end

            # Refused unless the entry is the user's words, or for a revoke
            # the viewer's Revoke.
            def words!(id, row, what)
                action = JSON.parse(row[:payload])["action"]
                return if action.nil? || action == what

                refuse("#{id} is a #{action} action: it carries no words " \
                       "to #{what} with")
            rescue JSON::ParserError
                refuse("#{id} is a malformed line: it carries no words")
            end
        end
    end
end
