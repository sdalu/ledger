# frozen_string_literal: true

# A journal at schema 35 for the test of migration 036: two ledgers, goals
# and criteria written by events at fixed times. Ledger one: g1 and the
# criterion `a` at 100, `b` at 200, g2 at 300, `later` at 400, and
# `unwritten`, which no event carries. Ledger two: g3 and `with` at 50,
# `early` at 10, before its goal.
module CriterionGoalJournal
    def build(path)
        db = connect(path)
        migrate_db(db, 35)
        @one = ledger(db, "one")
        @two = ledger(db, "two")
        @goal_of = {}
        seed(db)
    ensure
        db&.disconnect
    end

    def seed(db)
        written(db, @one, 100, goal: "g1", criterion: "a")
        written(db, @one, 200, criterion: "b")
        written(db, @one, 300, goal: "g2")
        written(db, @one, 400, criterion: "later")
        written(db, @two, 50, goal: "g3", criterion: "with")
        written(db, @two, 10, criterion: "early")
        db[:criteria].insert(ledger_id: @one, n: 9, mark: " ",
                             text: "unwritten")
        written(db, @two, 500)
        written(db, @one, 600)
    end

    # One event of LEDGER at AT, with the rows of the goal and the
    # criterion named, if any.
    def written(db, ledger, at, goal: nil, criterion: nil)
        event = db[:events].insert(ledger_id: ledger, at:, actor: "cli",
                                   command: "x", argv: "[]")
        rows(db, event, "goals", goal(db, ledger, goal)) if goal
        return unless criterion

        rows(db, event, "criteria", criterion(db, ledger, criterion))
    end

    def goal(db, ledger, title)
        @goal_of[title] = db[:goals].insert(
            ledger_id: ledger, n: @goal_of.size + 1, stamp: "s", title:,
            short: "g", quote: "q", date: "2026-12-25", revised: false
        )
    end

    def criterion(db, ledger, text)
        n = db[:criteria].where(ledger_id: ledger).count + 1
        db[:criteria].insert(ledger_id: ledger, n:, mark: " ", text:)
    end

    def rows(db, event, table, id)
        db[:event_rows].insert(event_id: event, tbl: table, row_id: id,
                               before: nil, after: "{}")
    end

    def ledger(db, name)
        db[:ledgers].insert(place: "/work/#{name}", name: "", project: name,
                            created_at: 0)
    end
end
