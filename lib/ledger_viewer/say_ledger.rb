# frozen_string_literal: true

require_relative "say_read"

module LedgerViewer
    # The user's words on the ledger itself: its Close and its Abandon,
    # and the mark read on an ask's answer (SayRead), each sent with no
    # text as well.
    module SayLedger
        include SayRead

        WORDS = %i[close abandon read].freeze
        # The refs of the words that stand on a card of their own.
        KINDS = { /\AU\p{Nd}+\z/ => :read }.freeze

        private

        def ledger_word?(kind) = WORDS.include?(kind)

        def ledger_word(kind, ref, fields)
            case kind
            when :close then close
            when :abandon then abandon
            else read_mark(ref, fields)
            end
        end

        # The ledger closed on the user's word: offered only when the
        # status line proposes it, which it stops doing once any entry,
        # a Close sent before among them, waits to be filed.
        def close
            return if @reading.ready_to_close?

            refuse(409, "This ledger is not ready to close: its status " \
                        "no longer proposes it; reload the page.")
        end

        # The ledger abandoned on the user's word: offered on any live
        # ledger, once; a second waits for the first to be filed, and a
        # close asked excludes it until the session files the close.
        def abandon
            unless @reading.unfiled_on("close").empty?
                refuse(409, "Closing this ledger is already asked and not " \
                            "filed yet: it cannot be abandoned as well.")
            end
            return if @reading.unfiled_on("abandon").empty?

            refuse(409, "Abandoning this ledger is already asked and not " \
                        "filed yet.")
        end
    end
end
