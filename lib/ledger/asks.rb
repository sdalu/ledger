# frozen_string_literal: true

require "ledger/text/fold"

module Ledger
    # The user's asks, `U<n>` (docs/journal.md, section 1): what each
    # state change of an ask writes, and the words that name an ask. A
    # state change refuses a row in the wrong state before it writes
    # anything; the caller holds the write (a Change).
    #
    #     Asks.answer(change, row, "the answer")
    #     Asks.read(change, row, by: "page")
    #
    # States: asked, answered (an answer filed, not read), read, acted-on,
    # superseded. The unread ones are those answered and not read: an
    # ask read, acted on or superseded is settled in the user's mind.
    module Asks
        ID = /\AU([1-9]\d*)\z/
        UNDER = /\A(?<kind>[POG])(?<n>[1-9]\d*)\z/
        STATES = %w[asked answered read superseded acted-on].freeze
        # The asks the user is still waiting on or has not read.
        OPEN = %w[asked answered].freeze
        # The table each kind of item an ask sits under lives in.
        UNDER_TABLES = { "P" => :pieces, "O" => :questions,
                         "G" => :goals }.freeze

        module_function

        def id(row) = "U#{row[:n]}"

        # Whether the answer of ROW is filed and not yet read.
        def unread?(row) = row[:state] == "answered"

        # The ask TEXT names in the live ledger of CHANGE; Refused when
        # it is none of its asks.
        def find(change, text)
            raise Refused, "#{text} is not an ask (U<n>)" unless
                ID.match?(text)

            change.resolve(text).last
        rescue Unknown
            raise Refused, "#{text} is no ask of this ledger"
        end

        # [kind, row id] of the item TEXT (P3, O2, G1) names, as the
        # columns `under_kind` and `under_id` hold them; Refused when it
        # names no such item of the ledger.
        def under(change, text)
            match = UNDER.match(text.to_s) or
                raise Refused, "--under takes P<n>, O<n> or G<n>, not " \
                               "#{text.inspect}"
            [match[:kind], change.resolve(text).last[:id]]
        rescue Unknown
            raise Refused, "--under #{text}: no such item in this ledger"
        end

        # The id of the item ROW sits under (P3), nil when it sits under
        # none; SNAPSHOT is the ledger as written.
        def under_ref(snapshot, row)
            kind = row[:under_kind] or return
            item = snapshot[UNDER_TABLES.fetch(kind)]
                   .find { it[:id] == row[:under_id] }
            item && "#{kind}#{item[:n]}"
        end

        # The words of a title as a reader compares them: folded, with
        # no punctuation. Two asks of one ledger that read the same are
        # one ask asked twice.
        def normal(title)
            Text::Fold.fold(title).gsub(/[^\p{Alnum} ]/, "").squeeze(" ")
        end

        # The latest ask of the ledger whose title reads as TITLE, else
        # nil.
        def repeat_of(db, ledger_id, title)
            key = normal(title)
            db[:asks].where(ledger_id:).reverse(:n).all
                     .find { normal(it[:title]) == key }
        end

        # The ask of ROW as its line: `U3 title — state`.
        def line(row) = "#{id(row)} #{row[:title]} — #{row[:state]}"

        # An answer is filed on an ask not answered.
        def answer(change, row, text)
            refuse_state(row, %w[asked], "answered")
            change.update(:asks, row[:id], state: "answered", answer: text,
                                           answered_at: change.at)
        end

        # An answer is read, BY the page (a read entry) or the user's
        # word; -> the milliseconds since it was filed.
        def read(change, row, by:)
            refuse_state(row, %w[answered], "read")
            change.update(:asks, row[:id], state: "read", read_by: by,
                                           read_at: change.at)
            change.at - row[:answered_at]
        end

        # The answer is acted on: the work it called for was done.
        def acted(change, row)
            refuse_state(row, %w[answered read], "acted on")
            change.update(:asks, row[:id], state: "acted-on",
                                           acted_at: change.at)
        end

        # ROW is replaced by the ask BY (a row of the same ledger), and
        # stays as it was.
        def supersede(change, row, by)
            refuse_state(row, %w[asked answered read acted-on], "superseded")
            raise Refused, "#{id(row)} cannot replace itself" if
                by[:id] == row[:id]

            change.update(:asks, row[:id], state: "superseded",
                                           superseded_by: by[:id])
        end

        def refuse_state(row, allowed, verb)
            return if allowed.include?(row[:state])

            raise Refused, "#{id(row)} is #{row[:state]}, so it cannot be " \
                           "#{verb}: that is for an ask " \
                           "#{allowed.join(" or ")}"
        end
    end
end
