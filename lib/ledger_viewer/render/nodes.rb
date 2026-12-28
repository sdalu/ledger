# frozen_string_literal: true

require_relative "index_node"
require_relative "reading"

module LedgerViewer
    module Render
        # The Node (IndexNode) of each live ledger, kept by the ledgers'
        # Memo while the ledger has its version (and the minute): the
        # index and every ledger page's rail draw every ledger, and
        # reading and parsing each for it at every page would cost more
        # than the page. A node holds the times of what it says, never
        # an age: the page works those out from its own clock.
        class Nodes
            def initialize(ledgers) = @ledgers = ledgers

            # The Node of each of ENTRIES (Ledgers::Entry), in their order,
            # what moved since the mark (`moved`) left out: nil.
            def of(entries) = entries.map { node(it) }

            # The same, each with what moved in it (Ledgers#moved).
            def moved_of(entries)
                moved = @ledgers.derived.moved(entries)
                of(entries).map { it.with(moved: moved.fetch(it.ledger_id)) }
            end

            private

            def node(entry)
                @ledgers.derived.of(entry, :node) { made(entry) }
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
