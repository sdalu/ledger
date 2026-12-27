# frozen_string_literal: true

require "date"

require "ledger"

module Ledger
    # The standing grant of a ledger (docs/journal.md, section 1): the
    # user lets the word-gate hook pass a commit, a push or a merge under
    # conditions of its own (Hooks::GrantGate) instead of waiting for a
    # word on a piece. One `grants` row per ledger, none after a revoke;
    # it holds through the whole of its last day.
    #
    #     Grant.parse("push,commit")  # => ["commit", "push"]
    #     Grant.live(snapshot)        # => the row, nil when none or ended
    #     Grant.line(row)     # => "auto: commit, push until 2027-01-31"
    #     Grant.phrase(row)   # => "commit, push until 2027-01-31"
    module Grant
        ACTIONS = %w[commit push merge].freeze
        DAY = /\A\d{4}-\d{2}-\d{2}\z/

        module_function

        # TEXT's actions, each once, in the order ACTIONS lists them;
        # Refused when it names none or an action a grant never covers.
        def parse(text)
            given = text.to_s.split(/[,\s]+/).reject(&:empty?)
            raise Refused, "name the actions to allow: commit, push, merge" if
                given.empty?

            bad = given - ACTIONS
            return ACTIONS & given if bad.empty?

            raise Refused, "a grant covers commit, push and merge, not " \
                           "#{bad.join(", ")}"
        end

        # TEXT as the last day, YYYY-MM-DD, not yet past; Refused else.
        def day(text, now: Time.now)
            raise Refused, "--until is a date, YYYY-MM-DD" unless date?(text)
            raise Refused, "--until #{text} is already past" if
                text < now.strftime("%F")

            text
        end

        def date?(text)
            days = text.to_s.split("-").map(&:to_i)
            DAY.match?(text.to_s) && Date.valid_date?(*days)
        end

        # The grant row of SNAPSHOT that holds at NOW, nil when none or
        # its last day is past.
        def live(snapshot, now: Time.now)
            row = snapshot.grants.first
            row if row && holds?(row, now:)
        end

        # Whether the grant ROW holds at NOW: no end, or its last day not
        # past.
        def holds?(row, now: Time.now)
            row[:until_date].nil? || row[:until_date] >= now.strftime("%F")
        end

        # The live grant of SNAPSHOT when it covers ACTION.
        def covering(snapshot, action, now: Time.now)
            row = live(snapshot, now:)
            row if row && row[:actions].split(",").include?(action)
        end

        # `commit, push, merge until DATE`.
        def phrase(row)
            text = row[:actions].split(",").join(", ")
            row[:until_date] ? "#{text} until #{row[:until_date]}" : text
        end

        # What the status line says: `auto: ` and the phrase.
        def line(row) = "auto: #{phrase(row)}"

        # The status line's clause for SNAPSHOT: its line while the
        # grant holds, none otherwise.
        def clause(snapshot)
            row = live(snapshot)
            row ? [line(row)] : []
        end

        # What JSON v1 says of the live grant: {actions, until}, nil for
        # none.
        def json(snapshot, now: Time.now)
            row = live(snapshot, now:) or return

            { actions: row[:actions].split(","), until: row[:until_date] }
        end
    end
end
