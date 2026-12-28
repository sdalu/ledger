# frozen_string_literal: true

require "json"

require "ledger/read"

require_relative "render/age"

module LedgerViewer
    # The journal's part of a ledger's document, as text: a reader writes
    # into its document (the stale mark, what a delegate was seen to do),
    # so what is kept (Memo) is the text, and each reader parses its own.
    module DocumentText
        module_function

        # The document as the journal has it for the ledger LEDGER_ID,
        # its texts cleared of the private-use characters that bracket an
        # age: only the viewer's own Age.of may bracket one, and a
        # journal's text holding them would otherwise forge an element.
        def made(journal, ledger_id)
            Render::Age.strip(
                JSON.generate(Ledger::Read.ledger(journal, ledger_id))
            )
        end
    end
end
