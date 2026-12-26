# frozen_string_literal: true

require "ledger/outcomes"

# The ledger the moved-since tests read: four pieces, a question and an ask
# written at T0, then, after SINCE (a minute later), a question asked, a
# piece put to the user's word, another sent out, a question asked and
# closed, an ask answered, a criterion met and a trigger fired; and a write
# of P4 before SINCE.
module MovedSinceJournal
    T0 = 1_700_000_000_000
    MINUTE = 60_000
    SINCE = T0 + MINUTE

    def build
        write("import", [], at: T0) { first(it) }
        write("before", [], at: T0 + 1) { it.update(:pieces, 4, title: "P4") }
        asked
        awaited
        finished
        fired
    end

    def first(change)
        goal(change)
        criterion(change)
        (1..4).each { piece(change, title: "Piece #{it}") }
        question(change)
        change.insert(:asks, n: change.next_id("U"), title: "the user's words",
                             quote: "the user's message", asked_at: T0)
    end

    def asked
        write("q", [], at: T0 + (2 * MINUTE)) { question(it) }
    end

    # P1 put to the user's word, and edited; P2 sent out.
    def awaited
        write("w", [], at: T0 + (3 * MINUTE)) do |change|
            change.insert(:piece_awaits, piece_id: 1, position: 0,
                                         word: "commit")
        end
        write("o", [], at: T0 + (4 * MINUTE)) do |change|
            change.update(:pieces, 2, status: "out", claimed_by: "s1")
            change.update(:pieces, 1, doing: "waiting")
        end
    end

    # O3 asked and closed, U1 answered, D1 met.
    def finished
        write("c", [], at: T0 + (4 * MINUTE) + 1) { question(it) }
        write("x", [], at: T0 + (4 * MINUTE) + 2) { answered(it) }
        write("m", [], at: T0 + (8 * MINUTE)) do |change|
            change.update(:criteria, 1, mark: "x", evidence: "seen")
        end
    end

    def answered(change)
        change.update(:questions, 3, closed_at: T0 + (4 * MINUTE))
        change.update(:asks, 1, state: "answered", answer: "done",
                                answered_at: T0 + (4 * MINUTE))
    end

    def fired
        outcome(rule: "triggers.fired", ref: "P3", at: T0 + (9 * MINUTE))
    end

    # The mark of the ledger seen, as the viewer's post files it.
    def mark(id, at)
        outcome(rule: "page.ledger-seen", ledger_id: id, session: "viewer:ann",
                at:)
    end

    def outcome(**row)
        Ledger::Outcomes.write(
            [{ kind: "threads", ledger_id: @ledger[:id], **row }],
            path: db.opts[:database]
        )
    end

    def snapshot_now = Ledger::Snapshot.read(db, @ledger[:id])
end
