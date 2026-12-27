# frozen_string_literal: true

require "ledger/commands/decide"
require "ledger/grant"

module Ledger
    # One use of the standing grant (Grant), filed in the write CHANGE
    # holds: a decision by me, noted `standing grant`, naming the action,
    # the pieces and the commits, with a led_to edge to each piece. The
    # piece no longer awaits the word the action stands for, as a word
    # given on it would leave it. The hooks file it with `allow --used`
    # once the gate lets the action through, so a use is on file whatever
    # happened to the command after.
    #
    #     GrantUse.new(change, db).call("push", ["P3"], ["abc1234"])
    class GrantUse
        NOTE = "standing grant"

        # CHANGE is the write's; DB the journal's.
        def initialize(change, db)
            @change = change
            @db = db
        end

        # -> the line that says what was filed; Refused unless a grant
        # that holds covers ACTION, PIECES (P<n>) are verified and REFS
        # (commit ids) name something.
        def call(action, pieces, refs)
            covered!(action)
            raise Refused, "--refs names no commit" if refs.empty?

            rows = pieces.map { verified(it) }
            ref = decide(action, pieces, refs)
            rows.each { release(action, it) }
            "standing grant: #{action} #{[*pieces, *refs].join(" ")} (#{ref})"
        end

        private

        def covered!(action)
            unless Grant::ACTIONS.include?(action)
                raise Refused, "--used is #{Grant::ACTIONS.join(", ")}, not " \
                               "#{action.inspect}"
            end

            row = @db[:grants].where(ledger_id: @change.ledger_id).first
            return if row && Grant.holds?(row) &&
                      row[:actions].split(",").include?(action)

            raise Refused, "no standing grant that holds covers #{action}"
        end

        def verified(ref)
            _, row = @change.resolve(ref)
            return row if row[:status] == "verified"

            raise Refused, "#{ref} is #{row[:status]}: a grant is used on " \
                           "verified pieces"
        end

        def decide(action, pieces, refs)
            n = @change.next_id("X")
            date = Time.now.strftime("%F")
            body = "#{NOTE}: #{[action, *pieces, *refs].join(" ")}"
            text = "- #{date} — #{body} — by me (#{NOTE})"
            raise Refused, "not a decision line: #{text}" unless
                Commands::Decide::LINE.match?(text)

            @change.insert(:decisions, n:, date:, body:, by: "me", note: NOTE)
            pieces.each { @change.link("led_to", "X#{n}", it) }
            "X#{n}"
        end

        # The awaits row of the word ACTION and the scope lines of words
        # no longer awaited, taken off PIECE (a row).
        def release(action, piece)
            awaits = @db[:piece_awaits].where(piece_id: piece[:id])
            awaits.where(word: action).select_map(:id)
                  .each { @change.delete(:piece_awaits, it) }
            @db[:piece_scopes].where(piece_id: piece[:id])
                              .exclude(word: awaits.select_map(:word))
                              .select_map(:id)
                              .each { @change.delete(:piece_scopes, it) }
        end
    end
end
