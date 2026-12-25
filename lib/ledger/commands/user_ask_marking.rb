# frozen_string_literal: true

module Ledger
    module Commands
        # `user-ask PATH --not-an-ask QUOTE` (UserAsk includes it): the
        # session says a sentence of the user's last message is no ask. It
        # writes no ledger row: the mark is an `asks.marked-not-ask`
        # outcome row of this session, QUOTE its detail, which the
        # `ask-capture` Stop hook reads to settle the candidate. The quote
        # is checked against the transcript as any quote is (a warning).
        module UserAskMarking
            private

            # The title or U<n> of a command that is no mark.
            def subject!(subject)
                return subject if subject

                raise Refused.new("usage: ledger user-ask #{self.class::USAGE}",
                                  rule: "usage")
            end

            # Refused when the mark comes with a title or another move.
            def alone!(subject)
                refuse("--not-an-ask takes no title or U<n>") if subject
                return unless (self.class::MODES + self.class::FILING)
                              .any? { @opts.key?(it) }

                refuse("--not-an-ask stands alone")
            end

            # The mark of QUOTE, on the ledger at PATH.
            def mark(path, subject)
                alone!(subject)
                quote = line(@opts[:not_an_ask], "the quote")
                quoted!(quote)
                unless @opts[:dry_run]
                    note("marked-not-ask", quote,
                         ledger_id: journal.ledger(path)[:id])
                end
                @out.puts "not an ask: #{quote}"
                0
            end
        end
    end
end
