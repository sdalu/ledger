# frozen_string_literal: true

require "ledger/return_points"
require "ledger/threads_events"
require "ledger/tree"
require "ledger/triggers"

module Ledger
    # The life of a thread as events of the threads mechanisms, written
    # once a write has committed (docs/journal.md, section 1), from the
    # rows before and after it:
    #
    # - a piece that entered `deferred`: `threads.parked`;
    # - a piece that left it for a live status: `threads.resumed-trigger`
    #   when this write picked its trigger, else `resumed-return-point`
    #   when it also took the piece's return point, else
    #   `resumed-by-hand`;
    # - a piece verified or kept, a goal marked done, a question closed:
    #   `threads.done`; a piece dropped or obsolete: `threads.dropped`;
    # - the return points taken by the write (`return-points.taken`), and
    #   those left standing a day after a child ended, once for each
    #   (`return-points.ignored`, ReturnPoints).
    #
    #     ThreadsLife.after_write(journal, result)   # a Write::Result
    #
    # The outcome rows are their own write, so none is made inside a
    # transaction of the caller's (its lock would make this wait out the
    # busy timeout), and none can fail the write: a failure is one line
    # on stderr.
    module ThreadsLife
        DONE = %w[verified kept].freeze
        GONE = Tree::GONE

        module_function

        def after_write(journal, result)
            db = journal.db
            return if result.dry || db.in_transaction? ||
                      !db.table_exists?(:outcomes)

            ledger_id = result.event[:ledger_id]
            events(db, result).each do |mechanism, event, ref, detail|
                ThreadsEvents.record(mechanism:, event:, ref:, detail:,
                                     ledger_id:, path: journal.path, err: nil)
            end
        rescue StandardError => e
            warn "ledger: thread events not recorded: #{e.message}"
        end

        # [[mechanism, event, ref, detail]] of the write RESULT.
        def events(db, result)
            taken = ReturnPoints.taken(result.before, result.after)
            [*pieces(db, result, taken.to_h),
             *others(result.before, result.after),
             *taken.map { ["return-points", "taken", *it] },
             *ignored(db, result)]
        end

        def pieces(db, result, taken)
            was = result.before.pieces.to_h { [it[:id], it] }
            result.after.pieces.flat_map do |piece|
                old = was[piece[:id]]&.fetch(:status)
                next [] if old == piece[:status]

                piece(db, result, taken, old, piece)
            end
        end

        def piece(db, result, taken, old, piece)
            ref = Tree.id("P", piece)
            now = piece[:status]
            out = settled(ref, now)
            out << ["threads", "parked", ref, "until #{piece[:until]}"] if
                now == "deferred"
            out.push(*resume(db, result, taken, ref, [old, now]))
        end

        # The `resumed` event of a piece that went from OLD to NOW status
        # (`[old, now]`).
        def resume(db, result, taken, ref, (old, now))
            return [] unless old == "deferred" && !GONE.include?(now)

            [["threads", resumed(db, result, taken, ref), ref, "now #{now}"]]
        end

        # The `done` or `dropped` event of a piece that reached STATUS.
        def settled(ref, status)
            events = [("done" if DONE.include?(status)),
                      ("dropped" if GONE.include?(status))].compact
            events.map { ["threads", it, ref, status] }
        end

        # The event of the piece REF leaving `deferred`.
        def resumed(db, result, taken, ref)
            return "resumed-trigger" if picked?(db, result, ref)

            taken.key?(ref) ? "resumed-return-point" : "resumed-by-hand"
        end

        # Whether the write is the one that picked the trigger of REF.
        def picked?(db, result, ref)
            entry = Triggers.read(db, result.after)[ref]
            entry&.state == :picked && entry.picked_at == result.event[:at]
        end

        # The goals marked done and the questions closed by the write.
        def others(before, after)
            [["G", :goals, :done_at], ["O", :questions, :closed_at]]
                .flat_map do |letter, table, column|
                    newly(before[table], after[table], column).map do |row|
                        ["threads", "done", Tree.id(letter, row), nil]
                    end
                end
        end

        # The rows of AFTER whose COLUMN is set and was not in BEFORE.
        def newly(before, after, column)
            was = before.to_h { [it[:id], it[column]] }
            after.select { it[column] && !was[it[:id]] }
        end

        # The return points ignored in the ledger as the write left it,
        # those not recorded before.
        def ignored(db, result)
            ledger_id = result.event[:ledger_id]
            now = result.event[:at]
            ReturnPoints.ignored(result.after, now).filter_map do |ref, detail|
                seen = db[:outcomes].where(
                    kind: ThreadsEvents::KIND, ledger_id:, ref:, detail:,
                    rule: ThreadsEvents.rule("return-points", "ignored")
                )
                ["return-points", "ignored", ref, detail] unless seen.any?
            end
        end
    end
end
