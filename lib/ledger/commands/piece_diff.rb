# frozen_string_literal: true

require "ledger/staged_diff"
require "ledger/text/awaits"

module Ledger
    module Commands
        # `piece --diff [PATH]`, and `piece --awaits` naming commit: the
        # staged diff of the ledger's project, or of PATH, a worktree of
        # its repository, captured into the journal for the piece
        # (StagedDiff), a later capture replacing the one held. The git run
        # happens before the write opens. An empty index keeps the diff
        # held, and is refused when the piece holds none, since its commit
        # card would then ask the word with nothing to review. A project
        # that is no git working tree refuses `--diff`, and says so beside
        # `--awaits`, which then goes on.
        class PieceDiff
            # The capture the flags ask for, read before the write opens;
            # nil when they ask for none.
            def self.take(opts, place)
                return unless opts.key?("diff") || commit?(opts)

                new(opts, place).tap(&:read)
            end

            def self.commit?(opts)
                words = Text::Awaits.parse(opts["awaits"].to_s)
                words&.any? { |word, _| word == "commit" } || false
            end

            # PLACE: the directory of the ledger's address; the capture
            # reads the worktree `--diff PATH` names instead, once it is
            # checked to be one of the same repository.
            def initialize(opts, place)
                @opts = opts
                path = opts["diff"]
                @place = place
                @place = StagedDiff.worktree(place, path) if path.is_a?(String)
            end

            # Takes the capture; false when none is stored, `said` then
            # holds why.
            def read
                @capture = StagedDiff.capture(@place)
                @empty = @capture.nil?
                !@empty
            rescue Refused => e
                raise if @opts.key?("diff")

                @said = "diff: #{e.message}; none stored"
                false
            end

            # Stores the capture on PIECE (a row id), replacing the one it
            # held; `said` then says what was kept.
            def store(change, db, piece)
                held = db[:piece_diffs].where(piece_id: piece).get(:id)
                return unheld(held) unless @capture

                row = @capture.to_h.merge(event_id: change.event_id)
                if held
                    change.update(:piece_diffs, held, **row)
                else
                    change.insert(:piece_diffs, piece_id: piece, **row)
                end
                @said = stored
            end

            # Whether the gate stamp matches the tree captured: the green
            # gate a series word (SeriesConsume) waits for. False when
            # nothing is captured.
            def stamped?
                !@capture.nil? &&
                    Ledger::GateStamp.stamped?(@capture.place, @capture.tree)
            end

            # Prints the line saying what was captured, or why not.
            def say(out) = (out.puts @said if @said)

            private

            # Nothing captured: an empty index keeps a diff HELD, and with
            # none held is refused; a project that is no working tree
            # leaves `said` as `read` put it.
            def unheld(held)
                return unless @empty

                unless held
                    raise Refused, "nothing is staged in #{@place} and the " \
                                   "piece holds no diff: stage its change " \
                                   "there, or name the worktree holding it " \
                                   "staged with --diff PATH"
                end

                @said = "diff: nothing is staged; the one held stays"
            end

            def stored
                lines = @capture.diff.lines
                plus = lines.count { it.match?(/\A\+(?!\+\+)/) }
                minus = lines.count { it.match?(/\A-(?!--)/) }
                "diff: stored +#{plus} -#{minus}, tree " \
                    "#{@capture.tree[0, 7]}#{cut}"
            end

            def cut
                return "" unless @capture.cut?

                " (cut at #{StagedDiff::CAP / 1024} KiB of " \
                    "#{(@capture.size / 1024.0).ceil} KiB)"
            end
        end
    end
end
