# frozen_string_literal: true

module Ledger
    # A deliberate hold on a planned piece: the reason `piece --hold`
    # stored, which counts as cleared once every piece it names (P<n>)
    # has settled. A piece has settled when it is dropped or obsolete,
    # or verified or kept and not owing a landing: one that awaits a
    # commit or merge word and holds no commit yet has not landed its
    # change, so a hold on it stays. A reason that names no piece stays
    # until it is cleared by hand; `piece --hold` refuses a piece the
    # ledger lacks, so a stored one names pieces that exist.
    module Hold
        # The statuses in which a piece named by a hold has settled
        # whatever it awaits.
        GONE = %w[dropped obsolete].freeze
        # The statuses in which it has settled unless it owes a landing.
        DONE = %w[verified kept].freeze
        # The awaited words that owe a commit on the piece.
        LANDING = %w[commit merge].freeze
        NAMED = /\bP([1-9]\d*)\b/
        ASKED = /\bO([1-9]\d*)\b/

        # The ids of the pieces owing a landing: awaiting a commit or
        # merge word and holding no commit. AWAITS and COMMITS are the
        # `piece_awaits` and `piece_commits` rows.
        def self.owing(awaits, commits)
            held = commits.to_set { it[:piece_id] }
            owed = awaits.select { LANDING.include?(it[:word]) }
            owed.to_set { it[:piece_id] } - held
        end

        # The reason still in force on PIECE, among PIECES (the ledger's
        # rows) and the ids OWING a landing; nil when it has none, is not
        # planned, or has been released.
        def self.active(piece, pieces, owing)
            why = piece[:hold].to_s.strip
            return if why.empty? || piece[:status] != "planned"

            why unless released_why(why, pieces, owing)
        end

        # How the pieces the reason WHY names have settled, "P2 is
        # verified, P3 is dropped"; nil while one has not, or when it
        # names none.
        def self.released_why(why, pieces, owing)
            named = why.to_s.scan(NAMED).flatten.map(&:to_i)
            return if named.empty?

            rows = pieces.to_h { [it[:n], it] }
            return unless named.all? { settled?(rows[it], owing) }

            named.uniq.map { "P#{it} is #{rows[it][:status]}" }.join(", ")
        end

        def self.settled?(piece, owing)
            return false unless piece

            GONE.include?(piece[:status]) ||
                (DONE.include?(piece[:status]) && !owing.include?(piece[:id]))
        end

        # The n of each question the reason WHY names (O<n>): the user's
        # answers the piece waits on. A question settles by its answer,
        # not by a piece, so no release clears one.
        def self.asked(why) = why.to_s.scan(ASKED).flatten.map(&:to_i)
    end
end
