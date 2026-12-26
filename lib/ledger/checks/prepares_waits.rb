# frozen_string_literal: true

require "ledger/hold"

module Ledger
    module Checks
        # prepares-waits: an open question prepared by a piece (`ask
        # --by`, or a pending picture) that is held on that very question.
        # The question waits on the piece and the piece on the user's
        # answer, which the user is never shown while the piece prepares
        # it.
        module PreparesWaits
            WAITS = "%s is prepared by %s, which is held on %s (\"%s\"): " \
                    "have %s build it, `ledger piece PATH %s --builds %s` " \
                    "then `ledger ask PATH %s --by none`"

            HINTS = {
                "prepares-waits" =>
                    "a piece does not prepare a question its hold waits " \
                    "on; `bin/ledger piece PATH P<n> --builds O<n>` and " \
                    "`bin/ledger ask PATH O<n> --by none`, or clear the " \
                    "hold with `bin/ledger piece PATH P<n> --hold ''`"
            }.freeze

            module_function

            def problems(derive)
                derive.open_questions.flat_map do |question|
                    derive.preparing(question).filter_map do |piece|
                        waits(derive, question, piece)
                    end
                end
            end

            def waits(derive, question, piece)
                why = Hold.active(piece, derive.pieces, derive.owing) or
                    return
                return unless Hold.asked(why).include?(question[:n])

                ref = derive.qref(question)
                at = derive.ref(piece)
                format(WAITS, ref, at, ref, why, at, at, ref, ref)
            end
        end
    end
end
