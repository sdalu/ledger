# frozen_string_literal: true

require "json"

require_relative "helper"

# The ledger BETA with a goal and what the tree tests read of it: the
# `tree` rows, the `parent` links and the `threads` outcome rows.
class TreeCase < CommandCase
    ROUTE = ["--route", "haiku, effort: low"].freeze

    # A planned piece, its title the argument.
    def piece_new(title, *)
        ok("piece", BETA, "new", "--title", title, *ROUTE, *)
    end

    # G1 given a next step, so that threads can be opened under it.
    def goal_step(step = "write the first piece")
        ok("goal", BETA, "G1", "--next", step)
    end

    # The tree row of the item KIND and ROW id.
    def tree_row(kind, id)
        db[:tree].where(ledger_id: @beta, item_kind: kind, item_id: id).first
    end

    # The row id of the Nth piece, question or goal.
    def row_id(table, n) = db[table].where(ledger_id: @beta, n:).get(:id)

    # The parent of the item ID, as the document gives it.
    def parent_of(id)
        document["tree"].find { it["id"] == id }&.fetch("parent")
    end

    def document = JSON.parse(ok("show", BETA, "--json"))

    def parents = db[:links].where(kind: "parent").count

    def threads_rows
        db[:outcomes].where(kind: "threads").order(:id)
                     .select_map(%i[rule ref detail])
    end
end
