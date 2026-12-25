# frozen_string_literal: true

module Ledger
    # A snapshot's child rows by owner: each table grouped by its key once,
    # so that asking for every piece's rows reads the table once, not once
    # per piece.
    class RowIndex
        def initialize(snapshot)
            @snapshot = snapshot
            @grouped = {}
        end

        # The rows of TABLE whose KEY names OWNER, by position then id.
        def of(table, key, owner)
            groups = @grouped[[table, key]] ||=
                @snapshot[table].group_by { it[key] }
            groups.fetch(owner[:id], []).sort_by { [it[:position], it[:id]] }
        end
    end
end
