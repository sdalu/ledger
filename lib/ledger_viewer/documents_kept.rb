# frozen_string_literal: true

require "json"

require "ledger/read"

require_relative "render/age"

module LedgerViewer
    # The journal's part of a ledger's document, kept as text while the
    # ledger has no new event: every page of the viewer draws it again at
    # each change anywhere (the index reads every ledger), and a ledger
    # that did not change would otherwise be read from the journal and
    # written out again each time. The document also holds what time
    # alone changes (a piece stalls when its budget runs out, Derive), so
    # a kept text is good for TERM milliseconds. Text, not a Hash: a
    # reader writes into its document (the stale mark, what a delegate
    # was seen to do), and each reader parses its own.
    class DocumentsKept
        TERM = 60_000
        CLOCK = lambda do
            Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)
        end

        def initialize(journal, term: TERM, clock: CLOCK)
            @journal = journal
            @db = journal.db
            @term = term
            @clock = clock
            @held = {}
            @lock = Mutex.new
        end

        # The text of the ledger LEDGER_ID's document, made again
        # when its last event (id and time) is not the one kept, or when
        # the kept one is older than the term.
        def text(ledger_id)
            event = last_event(ledger_id)
            now = @clock.call
            held = @lock.synchronize { @held[ledger_id] }
            return held[2] if held && held[0] == event && now - held[1] < @term

            made = made(ledger_id)
            @lock.synchronize { @held[ledger_id] = [event, now, made] }
            made
        end

        private

        # The document as the journal has it, its texts cleared of the
        # private-use characters that bracket an age: only the viewer's
        # own Age.of may bracket one, and a journal's text holding them
        # would otherwise forge an element.
        def made(ledger_id)
            Render::Age.strip(
                JSON.generate(Ledger::Read.ledger(@journal, ledger_id))
            )
        end

        # The id and the time of the ledger's last event: what the
        # document's header says and what moves with each write.
        def last_event(ledger_id)
            @db[:events].where(ledger_id:)
                        .select { [max(:id).as(:id), max(:at).as(:at)] }
                        .first.values
        end
    end
end
