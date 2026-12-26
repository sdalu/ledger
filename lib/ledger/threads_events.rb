# frozen_string_literal: true

require "ledger/outcomes"

module Ledger
    # The events of the threads mechanisms as rows of `outcomes` (docs/
    # journal.md, section 1), kind `threads`, rule `MECHANISM.EVENT`, so
    # that `threads-report` can say of each mechanism how often it fired
    # and how often its output was acted on. Written through Outcomes: in
    # the journal at `path:` the caller holds, never raising, a failure
    # one line on ERR.
    #
    #     Ledger::ThreadsEvents.record(mechanism: "asks", event: "read-page",
    #                                  ref: "O3", address:, path:)
    #
    # A mechanism or event outside MECHANISMS is refused (false, one line
    # on ERR), not written: a misspelt event would be counted nowhere. A
    # ref that is no `P<n>` or `O<n>` (the column's check) is kept in the
    # detail as `ref REF`, so the row is still written.
    module ThreadsEvents
        KIND = "threads"
        REF = /\A[PO][1-9]\d*\z/

        # What a mechanism of the design (section 10) writes: `events`
        # every event it records, `acted` those of them that mean its
        # output was acted on (none for a mechanism whose events are all
        # cost), `measure` the baseline column it targets (the name of
        # the column in the baseline file), nil when it has none.
        Mechanism = Data.define(:events, :acted, :measure)

        MECHANISMS = {
            "threads" => Mechanism.new(
                %w[opened re-parented merged not-a-thread parked
                   resumed-return-point resumed-trigger resumed-by-hand done
                   dropped flagged wrong-session-matched],
                %w[resumed-return-point resumed-trigger resumed-by-hand],
                nil
            ),
            "asks" => Mechanism.new(
                %w[captured answered read-page read-word superseded acted-on
                   matched-repeat unfiled-held marked-not-ask],
                %w[read-page read-word acted-on], "repeat"
            ),
            "return-points" => Mechanism.new(%w[shown taken ignored],
                                             %w[taken], nil),
            "triggers" => Mechanism.new(%w[armed fired picked folded],
                                        %w[picked], nil),
            "replies" => Mechanism.new(
                %w[waiting-lines-shown code-untitled code-false-positive
                   detail-inline viewer-down taken-meanwhile], [], "code"
            ),
            "page" => Mechanism.new(
                %w[view-opened card-opened mark-made ledger-seen],
                %w[mark-made], nil
            ),
            "polls" => Mechanism.new(%w[typed], [], "poll"),
            "freshness" => Mechanism.new(%w[stale-shown write-after-stale],
                                         %w[write-after-stale], "stale"),
            "words" => Mechanism.new(
                %w[series-filed series-consumed carried carried-refused],
                %w[series-consumed carried], nil
            )
        }.freeze

        module_function

        # One row; -> true when it was written. ROW holds `ref:` (a P or O
        # item), `detail:` (free text; for a read, the milliseconds since
        # the answer) and the ledger as `ledger_id:`, else `address:` (the
        # live one there); `session:` is CLAUDE_CODE_SESSION_ID by default
        # (Outcomes); `changed: true` writes the row only when its detail
        # is not that of the last row of its rule for the session and
        # ledger.
        def record(mechanism:, event:, path:, err: $stderr, **row)
            unless known?(mechanism, event)
                err&.puts "ledger: threads event not recorded: unknown " \
                          "#{rule(mechanism, event)}"
                return false
            end

            ref, detail = fold_ref(row[:ref], row[:detail])
            where = row.slice(:ledger_id, :address, :session, :changed)
                       .compact
            Outcomes.write([{ kind: KIND, rule: rule(mechanism, event), ref:,
                              detail:, **where }], path:, err:)
        end

        def rule(mechanism, event) = "#{mechanism}.#{event}"

        def known?(mechanism, event)
            MECHANISMS[mechanism]&.events&.include?(event) || false
        end

        # The mechanism and event of a RULE of kind `threads`; nil when
        # it names none.
        def split(rule)
            mechanism, event = rule.to_s.split(".", 2)
            [mechanism, event] if known?(mechanism, event)
        end

        def fold_ref(ref, detail)
            return [ref, detail] if ref.nil? || REF.match?(ref.to_s)

            [nil, ["ref #{ref}", detail].compact.join("; ")]
        end
    end
end
