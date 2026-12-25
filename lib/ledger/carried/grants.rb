# frozen_string_literal: true

require "ledger/carried"

module Ledger
    module Carried
        # The user's grants and revocations of a carrier, read from what
        # the user said in this session: `@NAME carry my word` grants,
        # `@NAME stop carrying my word` revokes, the later of the two
        # for a name standing. They name a carrier, never identify one;
        # Peers binds the name to a session id.
        module Grants
            NAME = /@(?<name>[A-Za-z][\w.-]*)[,:]?/
            GRANT = /#{NAME}\s+carr(?:y|ies)\s+my\s+word/i
            REVOKE = /#{NAME}\s+stop\s+carrying\s+my\s+word/i
            Event = Data.define(:name, :kind, :at)

            module_function

            # The events of MESSAGES, [[ms, text]], oldest first.
            def events(messages)
                found = messages.each_with_index.flat_map do |(at, text), n|
                    scan(text, GRANT, :grant, at, n) +
                        scan(text, REVOKE, :revoke, at, n)
                end
                found.sort_by { it.first(2) }.map(&:last)
            end

            def scan(text, pattern, kind, at, order)
                text.to_s.scan(pattern).flatten.each_with_index.map do |name, n|
                    [at, [order, n], Event.new(name.downcase, kind, at)]
                end
            end

            # The last event of NAME, nil when none.
            def last(events, name)
                events.reverse.find { it.name == name.downcase }
            end
        end
    end
end
