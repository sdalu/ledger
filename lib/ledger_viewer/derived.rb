# frozen_string_literal: true

require_relative "document_text"
require_relative "memo"
require_relative "moved_lately"
require_relative "threads_facts"

module LedgerViewer
    # What the pages derive from a ledger's rows, made once per version of
    # the ledger and the minute (Memo): the text of its document, its
    # facts, what moved in it since it was marked seen. The pages' own
    # derivations (a node, a closed row) are kept in the same Memo.
    class Derived
        attr_reader :memo

        def initialize(journal, memo)
            @journal = journal
            @memo = memo
            @known = { live: [], closed: [] }
        end

        # The text of the ledger ENTRY's document (DocumentText).
        def text(entry)
            @memo.of(entry, :text) do
                DocumentText.made(@journal, entry.ledger_id)
            end
        end

        # The ThreadsFacts of the ledger ENTRY.
        def facts(entry)
            @memo.of(entry, :facts) do
                ThreadsFacts.read(@journal.db, entry.ledger_id)
            end
        end

        # {ledger id => what moved in the ledger since the user marked it
        # seen (MovedLately), or nil when it was never marked} for each of
        # ENTRIES: one statement reads every mark, and a ledger's reading
        # is made again when its mark, a trigger firing or its version
        # moves.
        def moved(entries)
            marks = MovedLately.marks(@journal.db)
            entries.to_h do |entry|
                [entry.ledger_id, moved_of(entry, marks[entry.ledger_id])]
            end
        end

        # The value of SLOT for ENTRY (Memo#of).
        def of(entry, slot, extra = nil, &) = @memo.of(entry, slot, extra, &)

        # LIST as the latest list of KIND (:live or :closed), each item
        # an entry or, with a block, what the block takes the entry of; the
        # ledgers of neither list lose what the memo kept of them. LIST.
        def known(kind, list, &entry)
            entry ||= :itself.to_proc
            @known = @known.merge(kind => list.map { entry.call(it).ledger_id })
            @memo.keep(@known.values.flatten)
            list
        end

        private

        def moved_of(entry, mark)
            return unless mark&.first

            @memo.of(entry, :moved, mark) do
                MovedLately.read(@journal.db, entry.ledger_id, mark.first)
            end
        end
    end
end
