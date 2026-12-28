# frozen_string_literal: true

require "ledger/gate_stamp"
require "ledger/series"
require "ledger/series_consume"

module Ledger
    # The commit word of a series filed after its pieces already await
    # commit (`word --series`): SeriesConsume runs only on the piece's own
    # write, which has passed by then. Run at the end of the filing's
    # write, it consumes the row of each named piece that awaits commit,
    # holds no commit and is not dropped or obsolete, when the tree its
    # held diff captured carries a green gate stamp; a piece whose tree is
    # not stamped, or that holds no diff, keeps waiting, and `said` says so.
    class SeriesLate
        # The held diff as SeriesConsume asks it: stamped for its tree.
        Held = Data.define(:place, :tree) do
            def stamped? = GateStamp.stamped?(place, tree)
        end

        attr_reader :consumed

        # CHANGE and DB are the filing write's.
        def initialize(change, db)
            @change = change
            @db = db
            @said = []
            @consumed = []
        end

        # The lines the consumptions said.
        attr_reader :said

        # PIECES: the rows the series names.
        def call(pieces)
            pieces.select { awaiting?(it) }.each { consume(it) }
            self
        end

        # Records each consumption once the write is done
        # (SeriesConsume#record).
        def record(result, path, err: $stderr)
            @consumed.each { it.record(result, path, err:) }
        end

        private

        def awaiting?(piece)
            return false if Series::GONE.include?(piece[:status])
            return false if @db[:piece_commits].where(piece_id: piece[:id]).any?

            @db[:piece_awaits].where(piece_id: piece[:id], word: "commit").any?
        end

        def consume(piece)
            held = @db[:piece_diffs].where(piece_id: piece[:id]).first
            diff = (Held.new(place: held[:place], tree: held[:tree]) if held)
            one = SeriesConsume.new(@change, @db, piece[:id], diff)
            one.call([["commit", nil]])
            @said << one.said if one.said
            @consumed << one if one.consumed
        end
    end
end
