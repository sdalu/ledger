# frozen_string_literal: true

require "ledger/piece_merged"
require "ledger/thread_moves"
require "ledger/tree"

module Ledger
    # `merge`: one thread folded into another of the same ledger, inside
    # the caller's write (a Change). It checks what may be merged
    # (refusals) and has ThreadMoves and PieceMerged move what hung from
    # the merged item to the target and end the item: a piece obsolete,
    # obsoleted by the target, a question closed as answered by a decision
    # by me that names the target.
    #
    #     ThreadMerge.new(change).call("P3", "P5")   # => Moved
    class ThreadMerge
        # What a merge moved: the two codes, the items re-parented, the
        # asks moved, and the other rows (waits, builds) re-pointed.
        Moved = Data.define(:from, :into, :children, :asks, :waits)

        # The status a piece merged away may have: unfinished, not in work.
        MERGEABLE = %w[planned back blocked deferred].freeze
        WHERE = "a merge never crosses ledgers"
        KIND = "a piece into a piece, a question into a question"

        def initialize(change)
            @change = change
            @db = change.db
        end

        # FROM merged into INTO, both codes of this ledger (P<n> or O<n>
        # of one kind); -> a Moved.
        def call(from, into)
            table, row = thread(from, "the item")
            target = thread(into, "--into", table).last
            refuse!(from, into, row, target)
            moves = ThreadMoves.new(@change, from, row, into, target)
            children, asks = moves.call
            Moved.new(from:, into:, children:, asks:,
                      waits: ended(table, moves, row, target))
        end

        private

        # The rows the end of the merged item re-pointed, counted.
        def ended(table, moves, row, target)
            return moves.question_end if table == :questions

            PieceMerged.new(@change, row, target).call
        end

        # [table, row] of the P<n> or O<n> TEXT names in this ledger; a
        # TABLE given is the one the code must be of.
        def thread(text, what, table = nil)
            code!(text, what)
            found, row = @change.resolve(text)
            return [found, row] if table.nil? || found == table

            raise Refused, "#{text} and the item merged are not of one " \
                           "kind: #{KIND}"
        rescue Unknown
            raise Refused, "#{what} #{text}: no such item in this ledger " \
                           "(#{WHERE})"
        end

        def code!(text, what)
            match = Tree::REF.match(text.to_s)
            return if match && %w[P O].include?(match[:kind])

            raise Refused, "#{what} takes P<n> or O<n> of this ledger, not " \
                           "#{text.inspect} (#{WHERE})"
        end

        def refuse!(from, into, row, target)
            raise Refused, "#{from} cannot be merged into itself" if
                row[:id] == target[:id]

            refuse_below!(from, into)
            refuse_done!(from, row)
            refuse_gone!(into, target)
        end

        def refuse_below!(from, into)
            snapshot = Snapshot.read(@db, @change.ledger_id)
            chain = Tree.above(Tree.read(snapshot), into)
            return unless chain.include?(from)

            raise Refused.new("#{into} is below #{from} (#{chain.join(" > ")}" \
                              "): a thread is not merged into one of its own",
                              rule: "tree-loop")
        end

        # The word that says why ROW is no thread still open, else nil.
        def closed(row)
            return (row[:closed_at] ? "answered" : nil) if
                row.key?(:closed_at)

            row[:status] unless MERGEABLE.include?(row[:status])
        end

        def refuse_done!(from, row)
            why = closed(row) or return
            if why == "out"
                raise Refused, "#{from} is out: a piece out is not made " \
                               "obsolete"
            end

            raise Refused, "#{from} is #{why}: a merge is for a thread still " \
                           "open"
        end

        def refuse_gone!(into, target)
            why = target.key?(:closed_at) ? closed(target) : gone(target)
            return unless why

            raise Refused, "#{into} is #{why}: nothing is merged into it"
        end

        def gone(piece)
            status = piece[:status]
            status if Tree::GONE.include?(status) || status == "verified"
        end
    end
end
