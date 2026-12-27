# frozen_string_literal: true

require "json"

require "ledger/asks"
require "ledger/commands/action_take"
require "ledger/commands/answer"

module Ledger
    module Commands
        # What each move of `user-ask` writes (UserAsk includes it): the
        # answer, the act, the replacement, and the read, which is the
        # user's to give: the viewer's read entry (`--take N<n>`) or their
        # explicit word found in this session's transcript (`--word
        # QUOTE`), never the session's own say-so. Each returns the event
        # it records, and the detail of that event (for a read, the
        # milliseconds since the answer).
        module UserAskMoves
            include ActionTake

            # What a move records: the event of the `asks` mechanism and
            # its detail.
            Moved = Data.define(:event, :detail)
            # The event of a read, by who gave it.
            READ_EVENTS = { "page" => "read-page",
                            "word" => "read-word" }.freeze
            READ_NEEDS = "reading is the user's: give the viewer's read " \
                         "entry (--take N<n>) or their explicit word " \
                         "(--word QUOTE), found in this session's transcript"

            private

            def do_answer(change, row)
                text = @opts[:answer].to_s.strip
                refuse("--answer is empty") if text.empty?
                Asks.answer(change, row, text)
                Moved.new("answered", Asks.id(row))
            end

            # Acted on, the viewer's entry taken when one is given.
            def do_acted(change, row)
                Asks.acted(change, row)
                file_entries(change, acting_on(row)) if takes.any?
                Moved.new("acted-on", Asks.id(row))
            end

            # Superseded, the viewer's entry taken when one is given.
            def do_by(change, row)
                by = Asks.find(change, @opts[:by].to_s)
                Asks.supersede(change, row, by)
                file_entries(change, superseding(row, by)) if takes.any?
                Moved.new("superseded", Asks.id(row))
            end

            def acting_on(row)
                ActionTake::Acting.new(action: "acted-on", item: Asks.id(row))
            end

            def superseding(row, by)
                ActionTake::Acting.new(action: "supersede", item: Asks.id(row),
                                       fields: { "by" => Asks.id(by) })
            end

            # Read on the page's entry or the user's word, one of them.
            def do_read(change, row)
                ids = takes
                word = @opts[:word]
                gate!(READ_NEEDS) if ids.empty? && !word
                if ids.any? && word
                    gate!("--take and --word are two ways to give the word: " \
                          "one")
                end
                by = ids.any? ? page(change, row, ids) : said(word)
                Moved.new(READ_EVENTS.fetch(by),
                          Asks.read(change, row, by:).to_s)
            end

            # The read entries of the ask IDS name, taken: "page".
            def page(change, row, ids)
                wrong = ids.zip(entries(change, ids))
                           .reject { |_, entry| read?(entry, row) }
                unless wrong.empty?
                    gate!("#{wrong.map(&:first).join(", ")} is no read entry " \
                          "of #{Asks.id(row)}")
                end
                take(change, ids)
                "page"
            end

            def read?(entry, row)
                entry[:ref] == Asks.id(row) &&
                    JSON.parse(entry[:payload])["read"] == true
            rescue JSON::ParserError
                false
            end

            # The user's WORD found in a message of theirs: "word". No
            # transcript found is a warning, as for every word.
            def said(word)
                found = transcript
                unchecked("word") unless found
                return "word" if found.nil? || found.quoted?(word)

                gate!("the word is in no message of the user's in this " \
                      "session's transcript: reading is theirs to give")
            end

            def gate!(message) = raise(Refused.new(message, rule: "word-gate"))
        end
    end
end
