# frozen_string_literal: true

require_relative "tree_case"

# BETA with a parked piece P1 and a piece P2 for it to watch: what the
# tests of a trigger's life share.
class TriggerCase < TreeCase
    HOUR = 3_600_000
    DAY = 24 * HOUR
    PARKED = ["--status", "deferred", "--until", "a trigger"].freeze

    def setup
        super
        piece_new("parked")
        piece_new("watched")
    end

    # P1 parked on SPEC.
    def park(spec) = ok("piece", BETA, "P1", *PARKED, "--trigger", spec)

    # The trigger of P1 as the journal says it stands at NOW.
    def entry(now: Ledger::Write.now)
        Ledger::Triggers.read(db, snapshot, now:)["P1"]
    end

    def state(**) = entry(**).state

    private

    def rules = threads_rows.map(&:first).grep(/\Atriggers\./)

    def commit(piece_id)
        write do |change|
            change.insert(:piece_commits, piece_id:, position: 0,
                                          sha: "a1b2c3d")
        end
    end

    def write(&)
        Ledger::Write.run(@journal, BETA, "piece", [], &)
    end

    def with_session(id)
        was = ENV.fetch("CLAUDE_CODE_SESSION_ID", nil)
        ENV["CLAUDE_CODE_SESSION_ID"] = id
        yield
    ensure
        ENV["CLAUDE_CODE_SESSION_ID"] = was
    end

    # A session of the waker's table seen in CWD a moment from now.
    def seen(id, cwd)
        @seen = (@seen || Ledger::Write.now) + 1
        row = { cwd:, at: @seen + HOUR }
        db[:sessions].insert_conflict(target: :session_id, update: row)
                     .insert(session_id: id, **row)
    end
end
