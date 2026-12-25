# frozen_string_literal: true

require_relative "tree_case"

# BETA with what the thread rules read: items whose last write is aged
# to a chosen time, side goals, threads under a thread, and a second
# live ledger beside it.
class ThreadFlagsCase < TreeCase
    DAY = Ledger::ThreadFlags::DAY
    NOW = 1_798_200_000_000
    GAMMA = "/work/beta/LEDGER-two.md"

    # The flags of BETA at NOW, as [rule, ref] pairs.
    def flagged(now: NOW)
        derive = Ledger::Derive.read(db, snapshot, now:)
        derive.flags.map { [it.rule, it.ref] }
    end

    # The item KIND and ROW last written at AT ms.
    def age(kind, row, at)
        db[:tree].where(ledger_id: @beta, item_kind: kind, item_id: row)
                 .update(touched_at: at)
    end

    # The Nth piece last written AGO ms before NOW.
    def age_piece(n, ago) = age("P", row_id(:pieces, n), NOW - ago)

    def age_noticed(row, ago) = age("Z", row, NOW - ago)

    # A goal block of BETA under G1 (which is given a next step).
    def side_goal(words, *)
        ok("goal", BETA, "--quote", "side goal about #{words}",
           "--title", "Side #{words}", "--short", words, "--parent", "G1", *)
    end

    def sides(count)
        goal_step
        count.times { side_goal("number #{it}") }
    end

    # A second live ledger at BETA's place whose goal is GOAL.
    def twin(title: "Build the thing", quote: "the thing, built now!")
        ok("new", GAMMA, "--goal", quote, "--title", title, "--short", "x",
           "--date", "2026-11-21", "--confirmed", "the user said so")
    end

    def refs(rule) = flagged.select { it[0] == rule }.map(&:last)
end
