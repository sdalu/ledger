# frozen_string_literal: true

module LedgerViewer
    # What a page derives from one ledger's journal rows, kept once per
    # ledger: the latest version only. A value is kept under the key
    # [the entry's version, the minute], so a write to the ledger, which
    # moves its version, replaces it, and so does the next minute, when
    # what time alone changes in a document (a piece stalls when its
    # budget runs out) shows. A write to another ledger touches nothing
    # here. A value that depends on more than the journal's rows
    # names the rest as `extra`, and is made again when it changes.
    #
    # Shared by the request threads: the map is guarded, and a value is
    # frozen (strings, times, hashes, arrays, Data and Struct, deeply)
    # before it is kept. Two threads missing at once both make the value;
    # the last kept stays.
    class Memo
        MINUTE = 60_000
        CLOCK = -> { (Time.now.to_f * 1000).to_i }

        # key: [version, minute]; slots: {name => [extra, value]}.
        Held = Data.define(:key, :slots)

        def initialize(clock: CLOCK)
            @clock = clock
            @held = {}
            @lock = Mutex.new
        end

        # The value of SLOT for ENTRY (Ledgers::Entry): the one kept for
        # its version and the minute, else what the block makes.
        def of(entry, slot, extra = nil)
            key = [entry.version, @clock.call / MINUTE]
            found = look(entry.ledger_id, key, slot)
            return found.last if found && found.first == extra

            value = freeze(yield)
            @lock.synchronize do
                store(entry.ledger_id, key, slot, extra, value)
            end
            value
        end

        # Drops every ledger not in IDS (their ledger ids).
        def keep(ids) = @lock.synchronize { @held.select! { ids.include?(it) } }

        # How many ledgers hold a value.
        def size = @lock.synchronize { @held.size }

        private

        def look(ledger_id, key, slot)
            @lock.synchronize do
                held = @held[ledger_id]
                held.slots[slot] if held && held.key == key
            end
        end

        def store(ledger_id, key, slot, extra, value)
            held = @held[ledger_id]
            held = @held[ledger_id] = Held.new(key:, slots: {}) unless
                held && held.key == key
            held.slots[slot] = [extra, value]
        end

        # Frozen all through for what it is made of; an object of another
        # class is left as it is (one of the pages' own, with state it
        # fills in as it is read).
        def freeze(value)
            case value
            when Hash then freeze_pairs(value)
            when Array then value.each { freeze(it) }.freeze
            when Data, Struct then freeze_members(value)
            when String, Time then value.freeze
            else value
            end
        end

        def freeze_members(value)
            value.to_h.each_value { freeze(it) }
            value.freeze
        end

        def freeze_pairs(hash)
            hash.each do |key, one|
                freeze(key)
                freeze(one)
            end
            hash.freeze
        end
    end
end
