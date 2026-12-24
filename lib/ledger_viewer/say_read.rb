# frozen_string_literal: true

module LedgerViewer
    # The user's mark on an answer they have read, sent from the threads
    # page's "Mark read": an entry on the ask, `read: true`, no text. The
    # session files it with `user-ask ... --read --take N<n>`; the page
    # never changes the ask itself.
    module SayRead
        private

        def read_mark(ref, fields)
            ask = @data.fetch("asks", []).find { it["id"] == ref }
            refuse(409, "#{ref} is no ask of this ledger.") unless ask
            unread!(ref, ask)
            fields["read"] = true
        end

        # Offered for an ask whose answer is filed and not read, once: a
        # second mark waits for the first to be filed.
        def unread!(ref, ask)
            unless ask["state"] == "answered"
                refuse(409, "#{ref} has no unread answer: it is " \
                            "#{ask["state"]}.")
            end
            return if @reading.unfiled_on(ref).empty?

            refuse(409, "#{ref} is already marked read, and not filed yet.")
        end
    end
end
