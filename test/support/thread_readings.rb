# frozen_string_literal: true

# A reading of just the rows the threads tree reads, for the tests of how
# a state or a parent is derived: goals, pieces, questions and answered
# questions as the ledger's document gives them, the fields the tree
# does not read left out.
module ThreadReadings
    Tree = LedgerViewer::Render::ThreadsTree
    Reading = LedgerViewer::Render::Reading

    def reading(goals: [goal("G1")], pieces: [], questions: [], closed: [],
                tree: [])
        Reading.new("goals" => goals, "pieces" => pieces,
                    "questions" => questions, "closed_questions" => closed,
                    "tree" => tree)
    end

    # The tree fields of item `id`, as the ledger's JSON gives them.
    def fields(id, parent: nil, step: nil, back: nil, trigger: nil)
        { "id" => id, "parent" => parent, "next_step" => step,
          "return_point" => back, "trigger" => trigger }
    end

    # A trigger as the ledger's JSON gives it, in STATE, armed at 12:00
    # on 2026-12-24 (UTC) and fired then once it has.
    def trigger(spec, state)
        at = "2026-12-24T12:00:00+00:00"
        { "spec" => spec, "state" => state, "armed_at" => at,
          "fired_at" => (at unless state == "armed"),
          "picked_at" => (at if state == "picked") }
    end

    def goal(id, **fields)
        { "id" => id, "title" => "goal #{id}", "done" => false,
          **fields.transform_keys(&:to_s) }
    end

    def piece(id, status = "planned", **fields)
        { "id" => id, "title" => "piece #{id}", "status" => status,
          "awaits" => [], "for" => [], "after" => [], "builds" => [],
          "settled" => false,
          "doing" => nil, "plan" => nil,
          "evidence" => nil, "kept_reason" => nil, "until" => nil,
          "attachments" => {},
          **fields.transform_keys(&:to_s) }
    end

    def question(id, **fields)
        { "id" => id, "title" => "question #{id}", "see" => [], "by" => nil,
          "attachments" => {},
          **fields.transform_keys(&:to_s) }
    end

    # The tree of a reading made of `rows` (reading's keywords).
    def tree_of(**rows) = Tree.new(reading(**rows))

    # The state of node `id` in the tree of `rows`.
    def state_of(id, **rows) = tree_of(**rows)[id].state
end
