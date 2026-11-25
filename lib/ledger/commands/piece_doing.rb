# frozen_string_literal: true

module Ledger
    module Commands
        # `piece --doing STEP`: the step the session itself is working a
        # piece at: one that is out or back, or verified and not yet
        # committed (merging, staging, gating it). Any change of status
        # clears it, as does a commit landing on a verified piece; a STEP
        # given for a piece in any other state is refused.
        module PieceDoing
            DOING_BUSY = "--doing marks a piece being worked on: out, " \
                         "back, or verified and not yet committed"
            WORKED = %w[out back].freeze

            # Whether the piece (a row, nil for a new one) holds commits in
            # DB, or the write's OPTS give it some.
            def self.committed?(db, old, opts)
                opts["commits"].to_s.strip != "" ||
                    (!old.nil? && !db[:piece_commits]
                                     .where(piece_id: old[:id]).empty?)
            end

            private

            def doing
                step = @opts["doing"].to_s.strip
                refuse(DOING_BUSY) if !workable? && !step.empty?
                return @row[:doing] = nil if !workable? || dropped?(step)
                return unless @opts.key?("doing")

                @row[:doing] = (step unless step.empty?)
            end

            # Whether the piece is in a state it can be worked on in.
            def workable?
                WORKED.include?(@row[:status]) ||
                    (@row[:status] == "verified" && !@committed)
            end

            # A change of status with no step given in the same write.
            def dropped?(step)
                @old && @row[:status] != @old[:status] && step.empty?
            end
        end
    end
end
