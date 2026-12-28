# frozen_string_literal: true

require_relative "index_node"
require_relative "reading"

module LedgerViewer
    module Render
        # The Node (IndexNode) of each live ledger as the rail draws it,
        # kept while the ledger's entry has the version it was made at:
        # every ledger page carries the rail, and reading and parsing
        # every ledger for it at each page would cost more than the page.
        # What moved since the mark is the index's own and is left out
        # (`moved` is nil). A node also holds what time alone changes (a
        # piece stalls when its budget runs out), so a kept one is good for
        # TERM milliseconds.
        class RailNodes
            TERM = 60_000
            CLOCK = lambda do
                Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)
            end

            def initialize(ledgers, term: TERM, clock: CLOCK)
                @ledgers = ledgers
                @term = term
                @clock = clock
                @held = {}
                @lock = Mutex.new
            end

            # The Node of each of ENTRIES (Ledgers::Entry), in their order.
            def of(entries) = entries.map { node(it) }

            private

            def node(entry)
                now = @clock.call
                held = @lock.synchronize { @held[entry.id] }
                if held && held[0] == entry.version && now - held[1] < @term
                    return held[2]
                end

                made = made(entry)
                @lock.synchronize do
                    @held[entry.id] = [entry.version, now, made]
                end
                made
            end

            def made(entry)
                document = @ledgers.read(entry)
                source = Source.new(entry:, reading: Reading.new(document),
                                    links: document.fetch("ledger"),
                                    facts: @ledgers.threads_facts(entry),
                                    moved: nil)
                IndexNode.new(source).node
            end
        end
    end
end
