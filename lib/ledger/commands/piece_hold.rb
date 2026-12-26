# frozen_string_literal: true

require "ledger/commands/prepares"
require "ledger/derive"
require "ledger/hold"

module Ledger
    module Commands
        # The pieces a `piece --hold WHY` names (P<n>) must be pieces of
        # the ledger: a hold on a piece that cannot settle never clears.
        # And it names no question the piece prepares (Prepares).
        class PieceHold
            # The line saying a hold written on P<n> was cleared at once,
            # and why, in SNAPSHOT (after the write); nil when it holds.
            def self.released(snapshot, n)
                derive = Derive.new(snapshot)
                piece = derive.pieces.find { it[:n] == n }
                return unless piece && piece[:status] == "planned"

                why = Hold.released_why(piece[:hold], derive.pieces,
                                        derive.owing)
                "hold released: #{why}" if why
            end

            def initialize(change, db, opts)
                @change = change
                @db = db
                @opts = opts
            end

            # PIECE: the row id of the piece the flags write.
            def check(piece)
                @opts["hold"].to_s.scan(Hold::NAMED).flatten.each do |n|
                    @change.resolve("P#{n}")
                rescue Unknown
                    raise Refused, "P#{n} is no piece of this ledger"
                end
                Prepares.hold!(@change, @db, piece, @opts["hold"].to_s)
            end
        end
    end
end
