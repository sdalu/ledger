# frozen_string_literal: true

require "json"

require "ledger/commands/answer"
require "ledger/inbox_action"
require "ledger/inbox_action_show"

module Ledger
    module Commands
        # Taking the entry of a tree action the viewer sent (InboxAction)
        # in the write of the command that files it, and only when it asked
        # for what the command does: `file_entries(change, acting)`. The
        # commands that do nothing else with `--take` include
        # ActionTakeWrite.
        module ActionTake
            include Taking

            # What a command does: the ACTION, on ITEM, with the FIELDS of
            # the entry it must carry (name => value).
            Acting = Data.define(:action, :item, :fields) do
                def initialize(action:, item:, fields: {}) = super

                def to_s = [action, item, *fields.values].join(" ")
            end

            private

            def file_entries(change, acting)
                unless acting
                    refuse("--take is for the entry of a tree action this " \
                           "command files")
                end
                ids = takes
                entries(change, ids).zip(ids).each do |row, id|
                    asked!(id, row, acting)
                end
                take(change, ids)
            end

            def asked!(id, row, acting)
                payload = JSON.parse(row[:payload])
                return if InboxAction.match?(payload, acting.action,
                                             acting.item, acting.fields)

                refuse("#{id} is not a request to #{acting}: it is " \
                       "#{request(payload)}")
            rescue JSON::ParserError
                refuse("#{id} is a malformed line: it asks for nothing")
            end

            def request(payload)
                return "no tree action" unless InboxAction.action?(payload)

                InboxActionShow.about(payload)
            end
        end
    end
end
