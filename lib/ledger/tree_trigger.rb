# frozen_string_literal: true

require "ledger/relations"
require "ledger/triggers"

module Ledger
    # What a trigger given to an item is checked against (TreeWrite mixes
    # it in): only a piece parks, so only a piece takes one; the text is one
    # of the closed list (Triggers); the piece or question it watches is in
    # this ledger, or in another that exists (`LEDGER:P<n>`), and not
    # already in the state it waits for; a ledger it waits to see closed
    # exists, is live and is another; a date is a day to come (else it
    # would fire as it is armed). A ledger named by its address is kept as
    # `L<id>`.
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

            watch(Triggers.parse(text)).text
        end

        # The spec to keep: SPEC, its ledger named `L<id>`.
        def watch(spec)
            case spec.kind
            when "state" then watch_state(*spec.args)
            when "ledger" then watch_ledger(spec.args.first)
            when "date" then watch_date(spec.args.first) || spec
            else spec
            end
        end

        def watch_state(ref, state)
            table, row, ref = watched(ref)
            there = table == :pieces ? row[:status] == state : row[:closed_at]
            if there
                raise Refused, "--trigger state #{ref} #{state}: #{ref} is " \
                               "already there, so it would never fire"
            end
            Triggers::Spec.new("state", [ref, state])
        end

        # [table, row, ref] of REF, `P<n>` here or `LEDGER:P<n>` in another
        # ledger, the ref with its ledger as `L<id>`.
        def watched(ref)
            name, code = ref.split(":", 2) if ref.include?(":")
            return [*@change.resolve(ref), ref] unless name

            ledger = other_ledger(name, "state #{ref}")
            return [*@change.resolve(code), code] if
                ledger[:id] == @change.ledger_id

            other_item(ledger, code, ref)
        rescue Unknown
            raise Refused, "--trigger state #{ref}: no such item in this " \
                           "ledger"
        end

        def other_item(ledger, code, ref)
            if ledger[:closed_at]
                raise Refused, "--trigger state #{ref}: L#{ledger[:id]} is " \
                               "closed, so it would never fire"
            end
            table = Change::TABLES.fetch(code[0])
            row = @db[table].where(ledger_id: ledger[:id],
                                   n: code[1..].to_i).first
            return [table, row, "L#{ledger[:id]}:#{code}"] if row

            raise Refused, "--trigger state #{ref}: no #{code} in " \
                           "#{Address.of(ledger)}"
        end

        def watch_ledger(name)
            ledger = other_ledger(name, "ledger #{name} closed")
            if ledger[:id] == @change.ledger_id
                raise Refused, "--trigger ledger #{name} closed: a ledger " \
                               "cannot wait for its own close"
            end
            if ledger[:closed_at]
                raise Refused, "--trigger ledger #{name} closed: it is " \
                               "closed already, so it would never fire"
            end
            Triggers::Spec.new("ledger", ["L#{ledger[:id]}", "closed"])
        end

        # The row of the ledger NAME names (an address or `L<id>`), which
        # must exist; the trigger WORDS is refused for one that does not.
        def other_ledger(name, words)
            Relations.resolve(@db, name)
        rescue Unknown => e
            raise Refused, "--trigger #{words}: #{e.message}"
        end

        def watch_date(text)
            return unless Time.new(*text.split("-").map(&:to_i)).to_i * 1000 <=
                          @change.at

            raise Refused, "--trigger date #{text}: that day has begun, so " \
                           "it would fire at once; name a later one"
        end
    end
end
