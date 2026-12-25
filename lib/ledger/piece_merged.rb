# frozen_string_literal: true

module Ledger
    # The end of a piece merged into another (ThreadMerge), inside the
    # caller's write: it is obsolete by the target and awaits nothing; the
    # pieces that waited after it wait after the target, and the questions
    # it built are built by the target.
    class PieceMerged
        def initialize(change, row, target)
            @change = change
            @db = change.db
            @row = row
            @target = target
        end

        # -> how many rows were re-pointed.
        def call
            waits = after_links.size + builds.size
            @change.update(:pieces, @row[:id], status: "obsolete",
                                               obsoleted_by_id: @target[:id],
                                               claimed_by: nil, hold: nil,
                                               doing: nil, kept_reason: nil,
                                               until: nil)
            words
            waits
        end

        private

        # Its awaited words and their scope go with it.
        def words
            %i[piece_awaits piece_scopes].each do |table|
                @db[table].where(piece_id: @row[:id]).select_map(:id)
                          .each { @change.delete(table, it) }
            end
        end

        def after_links
            links = @db[:piece_links].where(kind: "after", after_id: @row[:id])
                                     .all
            links.each { follow(it) }
        end

        # LINK now names the target, or goes when the waiter is the
        # target or already waits after it.
        def follow(link)
            if repeated?(link)
                @change.delete(:piece_links, link[:id])
            else
                @change.update(:piece_links, link[:id],
                               after_id: @target[:id])
            end
        end

        def repeated?(link)
            link[:piece_id] == @target[:id] ||
                @db[:piece_links].where(piece_id: link[:piece_id],
                                        kind: "after",
                                        after_id: @target[:id]).any?
        end

        def builds
            ids = @db[:questions].where(built_by_id: @row[:id]).select_map(:id)
            ids.each do |id|
                @change.update(:questions, id, built_by_id: @target[:id])
            end
        end
    end
end
