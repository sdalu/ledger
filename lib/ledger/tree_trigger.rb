# frozen_string_literal: true

require "ledger/triggers"

module Ledger
    # What a trigger given to an item is checked against (TreeWrite mixes
    # it in): only a piece parks, so only a piece takes one; the text is one
    # of the closed list (Triggers); the piece or question it watches is in
    # this ledger and not already in the state it waits for; a date is a
    # day to come (else it would fire as it is armed).
    module TreeTrigger
        private

        # The canonical text of the trigger TEXT for an item of KIND, or nil
        # for the empty one, which takes the trigger off.
        def trigger_text(kind, text)
            return if text.to_s.strip.empty?
            unless kind == "P"
                raise Refused, "--trigger is for pieces, the only items that " \
                               "park, not for #{Tree::TABLES.fetch(kind)}"
            end

            spec = Triggers.parse(text)
            watch(spec)
            spec.text
        end

        def watch(spec)
            case spec.kind
            when "state" then watch_state(*spec.args)
            when "date" then watch_date(spec.args.first)
            end
        end

        def watch_state(ref, state)
            table, row = @change.resolve(ref)
            there = table == :pieces ? row[:status] == state : row[:closed_at]
            return unless there

            raise Refused, "--trigger state #{ref} #{state}: #{ref} is " \
                           "already there, so it would never fire"
        rescue Unknown
            raise Refused, "--trigger state #{ref}: no such item in this " \
                           "ledger"
        end

        def watch_date(text)
            return unless Time.new(*text.split("-").map(&:to_i)).to_i * 1000 <=
                          @change.at

            raise Refused, "--trigger date #{text}: that day has begun, so " \
                           "it would fire at once; name a later one"
        end
    end
end
