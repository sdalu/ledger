# frozen_string_literal: true

require_relative "tree_case"

# The ledger BETA as the `merge` and `not-a-thread` tests share it: P1
# the target, P2 the item merged with a piece, a question and an ask
# under it, and O1, O2 two open questions.
class MergeCase < TreeCase
    def setup
        super
        goal_step
        piece_new("target", "--next", "go on", "--parent", "G1")
        piece_new("merged", "--next", "go on", "--parent", "G1")
        piece_new("kid", "--parent", "P2")
        ok("user-ask", BETA, "Fold the two", "--quote", "fold them",
           "--under", "P2")
        2.times { question }
    end

    def question
        ok("ask", BETA, "Which palette wins?", "--title", "Palette choice",
           "--problem", "colours clash", "--risk", "2/10 — a redraw",
           "--no-picture", "words alone")
    end

    # The parent of the piece or question of this ledger, by its id.
    def under(id) = parent_of(id)

    def piece_row(n) = db[:pieces].where(ledger_id: @beta, n:).first

    def asks_under(kind, id) = db[:asks].where(under_kind: kind, under_id: id)

    def events = db[:events].count

    def merged_rows
        db[:outcomes].where(rule: "threads.merged").select_map(%i[ref detail])
    end
end
