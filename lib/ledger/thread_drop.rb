# frozen_string_literal: true

require "ledger/abandon"
require "ledger/expiry"
require "ledger/tree"

module Ledger
    # `not-a-thread`: an item that was taken for a thread and is none,
    # undone inside the caller's write (a Change) and recorded as a
    # correction, a decision by me. A planned piece is dropped, a noticed
    # line retired. A piece out or done is work, not a mistake of opening,
    # and an ask stays in the user's words: refused.
    #
    #     ThreadDrop.new(change).call("P3", why: "a passing remark")
    class ThreadDrop
        # What the correction did: the code and the verb it is reported by.
        Dropped = Data.define(:code, :done)

        # The status a piece taken out of the threads may have.
        DROPPABLE = %w[planned blocked deferred].freeze
        # The default reason a noticed line is retired with.
        RETIRED = "not a thread"
        # Every ask is kept in the user's words, superseded ones too.
        ASK = "an ask stays: supersede it (user-ask PATH U<n> --by U<m>) " \
              "or mark it acted on; a message that was not an ask is " \
              "marked with user-ask PATH --not-an-ask QUOTE"

        def initialize(change)
            @change = change
            @db = change.db
        end

        # CODE (P<n> or Z<n>) undone; WHY and QUOTE (the user's
        # word) go in the correction's decision; -> a Dropped.
        def call(code, why: nil, quote: nil)
            match = Tree::REF.match(code.to_s)
            refuse_kind!(code, match)
            row = resolve(code)
            done = send(:"undo_#{match[:kind].downcase}", code, row, why)
            correct(code, why, quote)
            Dropped.new(code:, done:)
        end

        private

        def resolve(code) = @change.resolve(code).last

        def refuse_kind!(code, match)
            return if match && %w[P Z].include?(match[:kind])

            raise Refused, ASK if match&.[](:kind) == "U"

            raise Refused, "not-a-thread takes P<n> or Z<n>, not " \
                           "#{code.inspect}"
        end

        def undo_p(code, row, _why)
            status = row[:status]
            unless DROPPABLE.include?(status)
                raise Refused, "#{code} is #{status}: only a piece still " \
                               "planned is taken out of the threads"
            end
            Abandon.drop(@change, @db, row[:id])
            @change.update(:pieces, row[:id], until: nil, kept_reason: nil)
            "dropped"
        end

        def undo_z(code, row, why)
            unless Expiry.live?(row)
                raise Refused, "#{code} is already out of the live list " \
                               "(#{Expiry.mark(row).strip})"
            end
            @change.update(:noticed, row[:id], retired_why: why || RETIRED,
                                               retired_event_id:
                                               @change.event_id)
            "retired"
        end

        # The correction: a decision by me that says what was undone and,
        # when given, the user's word.
        def correct(code, why, quote)
            body = "#{code} is not a thread"
            body += ": #{why}" if why
            body += ". The user said: \"#{quote}\"" if quote
            date = Time.now.strftime("%F")
            @change.insert(:decisions, n: @change.next_id("X"), date:, body:,
                                       by: "me", subject: nil)
        end
    end
end
