# frozen_string_literal: true

require "ledger/commands/decide"
require "ledger/series"
require "ledger/threads_events"

module Ledger
    # The commit word of a series (Series), consumed by the write that
    # makes its piece await commit: when the gate stamp matches the staged
    # tree the write captured (PieceDiff#stamped?), the same write files a
    # decision by user on the piece quoting the series word, `P3: "commit"
    # (series, QUOTE)`, with the led_to edge `word` writes, and the piece
    # no longer awaits commit. Without a green stamp nothing is consumed,
    # the piece awaits as before, and `said` says the series word waits.
    class SeriesConsume
        attr_reader :said, :consumed

        # CHANGE and DB are the write's; PIECE is the row id; DIFF the
        # PieceDiff of the write, nil when it took none.
        def initialize(change, db, piece, diff)
            @change = change
            @db = db
            @piece = piece
            @diff = diff
        end

        # AWAITS is the piece's [[word, what]] after the write.
        def call(awaits)
            return unless awaits.any? { it.first == "commit" }

            row = pending or return
            return wait(row) unless @diff&.stamped?

            consume(row)
        end

        # Records the consumption in the journal at PATH, once the write
        # is done; nothing for a dry run or a write that consumed none.
        def record(result, path, err: $stderr)
            return unless consumed && !result.dry

            ThreadsEvents.record(
                mechanism: Series::MECHANISM, event: "series-consumed",
                ref: "P#{piece[:n]}", detail: "series #{consumed}: commit",
                ledger_id: result.after.ledger_id, path:, err:
            )
        end

        private

        # The oldest series row of the piece whose commit word is still
        # to come.
        def pending
            @db[:series_words].where(piece_id: @piece, decision_id: nil,
                                     dropped_at: nil)
                              .where(Sequel.like(:words, "%commit%"))
                              .order(:id).first
        end

        def piece = @db[:pieces].where(id: @piece).first

        def wait(row)
            @said = "series word: commit waits for a green gate: the " \
                    "staged tree has no gate stamp (#{row[:quote]})"
        end

        def consume(row)
            ref = "P#{piece[:n]}"
            n = @change.next_id("X")
            decision = file(n, ref, row)
            @change.link("led_to", "X#{n}", ref)
            @change.update(:series_words, row[:id], decision_id: decision)
            release
            @consumed = row[:event_id]
            @said = "series word: commit given on #{ref} (#{row[:quote]})"
        end

        def file(n, ref, row)
            date = Time.now.strftime("%F")
            body = "#{ref}: \"commit\" (series, #{row[:quote]})"
            text = "- #{date} — #{body} — by user"
            raise Refused, "not a decision line: #{text}" unless
                Commands::Decide::LINE.match?(text)

            @change.insert(:decisions, n:, date:, body:, by: "user")
        end

        # The commit word is given: the piece no longer awaits it, nor
        # keeps the scope line of a word not awaited.
        def release
            rows = @db[:piece_awaits].where(piece_id: @piece)
            rows.where(word: "commit").select_map(:id)
                .each { @change.delete(:piece_awaits, it) }
            @db[:piece_scopes].where(piece_id: @piece)
                              .exclude(word: rows.select_map(:word))
                              .select_map(:id)
                              .each { @change.delete(:piece_scopes, it) }
        end
    end
end
