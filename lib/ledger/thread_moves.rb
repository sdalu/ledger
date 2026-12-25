# frozen_string_literal: true

require "ledger/tree"
require "ledger/tree_write"

module Ledger
    # What a merge moves from the merged thread ROW (code FROM) to the
    # target (code INTO, row TARGET), inside the caller's write: the
    # items under it and its asks; and the end of a question, closed as
    # `answer` closes one, by a decision of the session's own.
    class ThreadMoves
        def initialize(change, from, row, into, target)
            @change = change
            @db = change.db
            @from = from
            @row = row
            @into = into
            @target = target
        end

        # -> [the items re-parented, the asks moved].
        def call = [reparent, move_asks]

        # The merged question closed, the target its answer; -> 0 rows
        # re-pointed.
        def question_end
            n = @change.next_id("X")
            @change.insert(:decisions, n:, date: Time.now.strftime("%F"),
                                       body: "#{@from}: merged into #{@into}",
                                       by: "me", subject: @from)
            @change.update(:questions, @row[:id], closed_at: Write.now)
            @change.link("answers", "X#{n}", @from)
            0
        end

        private

        # The items under the merged one go under the target; -> their
        # count.
        def reparent
            edges = @db[:links].where(ledger_id: @change.ledger_id,
                                      kind: "parent", to_kind: @from[0],
                                      to_row: @row[:id]).all
            edges.each do |edge|
                @change.update(:links, edge[:id], to_kind: @into[0],
                                                  to_row: @target[:id])
            end
            TreeWrite.touch(@change, Tree::TABLES.fetch(@into[0]),
                            @target[:id])
            edges.size
        end

        def move_asks
            asks = @db[:asks].where(ledger_id: @change.ledger_id,
                                    under_kind: @from[0], under_id: @row[:id])
                             .select_map(:id)
            asks.each do |id|
                @change.update(:asks, id, under_kind: @into[0],
                                          under_id: @target[:id])
            end
            asks.size
        end
    end
end
