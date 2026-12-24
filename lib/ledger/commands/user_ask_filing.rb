# frozen_string_literal: true

require "ledger/asks"

module Ledger
    module Commands
        # Filing a new ask (UserAsk includes it): the quote checked, a
        # title that repeats an earlier ask refused unless `--new`, the
        # row written under its item.
        module UserAskFiling
            private

            # A new ask.
            def file(path, title)
                title = line(title, "the title")
                quote = quote!
                result = filed(path, title, quote, repeated(path, title))
                row = ask_of(result, result.value)
                emit(result, path, first: result.value,
                                   lines: [Asks.line(row)])
                record(result, "captured", row, result.value)
                0
            end

            # The quote, checked against the transcript (a warning).
            def quote!
                quote = need(:quote).strip
                refuse("--quote is empty") if quote.empty?
                quoted!(quote)
                quote
            end

            def filed(path, title, quote, earlier)
                write(path) do |change|
                    ref = "U#{change.next_id("U")}"
                    change.own = ref
                    change.insert(:asks, n: ref[1..].to_i, title:, quote:,
                                         asked_at: change.at,
                                         repeat_of: earlier&.fetch(:id),
                                         **under(change))
                    ref
                end
            end

            def under(change)
                kind, id = Asks.under(change, @opts[:under]) if @opts[:under]
                { under_kind: kind, under_id: id }
            end

            # The earlier ask TITLE repeats, refused with a pointer to it
            # unless `--new`; the refusal is an event of its own.
            def repeated(path, title)
                ledger_id = journal.ledger(path)[:id]
                earlier = Asks.repeat_of(journal.db, ledger_id, title)
                return earlier if earlier.nil? || @opts[:new]

                note("matched-repeat", Asks.id(earlier), ledger_id:) unless
                    @opts[:dry_run]
                raise Refused.new(
                    "#{Asks.line(earlier)} asks the same: read its answer " \
                    "there; --new files it again", rule: "ask-repeat"
                )
            end
        end
    end
end
