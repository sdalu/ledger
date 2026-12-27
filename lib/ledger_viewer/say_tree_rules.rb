# frozen_string_literal: true

require "ledger/tree"

require_relative "say_tree_items"

module LedgerViewer
    # What a tree action is checked against in the ledger's JSON v1
    # document (SayTree, SayTreeItems): the thread it goes under or into
    # is live, no thread goes under itself, and what an action needs of
    # its item.
    module SayTreeRules
        include SayTreeItems

        # The pieces a not-a-thread takes out of the threads.
        DROPPABLE = %w[planned blocked deferred].freeze

        private

        # A thread an action puts something under, or into: it is one
        # (not an ask or a noticed line) and not done.
        def live!(code, what)
            letter = code[0]
            row = Ledger::Tree::PARENTS.include?(letter) && thread_row(code)
            unless row
                refuse(409, "#{what} #{code} is no thread of this ledger.")
            end
            return unless done?(letter, row)

            refuse(409, "#{what} #{code} is #{ended(letter, row)}.")
        end

        def do_re_parent(fields)
            return if fields["parent"] == "none"

            live!(fields["parent"], "The parent")
            looped!(fields["item"], fields["parent"])
        end

        # The parent is not the item, nor anything below it.
        def looped!(item, parent)
            chain = [parent]
            while (up = tree_rows[chain.last]&.fetch("parent")) &&
                  !chain.include?(up)
                chain << up
            end
            return unless chain.include?(item)

            refuse(409, "#{parent} is #{item} or below it: a thread " \
                        "cannot sit under itself.")
        end

        def do_merge(fields)
            item = fields["item"]
            into = fields["into"]
            live!(into, "The target")
            refuse(409, "#{item} cannot be merged into itself.") if
                item == into
            unless item[0] == into[0]
                refuse(409, "#{item} and #{into} are not of one kind: a " \
                            "piece into a piece, a question into a question.")
            end
            looped!(item, into)
        end

        def do_not_a_thread(fields)
            item = fields["item"]
            return unless item.start_with?("P")

            status = thread_row(item)["status"]
            return if DROPPABLE.include?(status)

            refuse(409, "#{item} is #{status}: only a piece still planned " \
                        "is taken out of the threads.")
        end

        def do_done_and_back(fields)
            item = fields["item"]
            return if tree_rows[item]&.fetch("parent")

            refuse(409, "#{item} sits under no thread: there is nothing to " \
                        "go back to.")
        end

        # A noticed line is kept once.
        def do_keep(fields)
            item = fields["item"]
            row = noticed_rows.find { it["id"] == item }
            kept = row && row["kept_why"]
            return unless kept

            refuse(409, "#{item} is already kept: #{kept}.")
        end

        # An ask is acted on once its answer is filed: answered or read.
        def do_acted_on(fields)
            item = fields["item"]
            state = ask_rows.find { it["id"] == item }["state"]
            return if %w[answered read].include?(state)

            refuse(409, "#{item} is #{state}: only an answered or read ask " \
                        "is acted on.")
        end

        # The grant is revoked once, and only while it holds.
        def do_revoke(_fields)
            refuse(409, "This ledger has no standing grant to revoke.") unless
                @data["grant"]
            return unless @reading.revoke_sent?

            refuse(409, "The revoke is already sent and not filed.")
        end

        def do_supersede(fields)
            by = fields["by"]
            item = fields["item"]
            refuse(409, "#{item} cannot be superseded by itself.") if
                by == item
            return if ask_rows.any? { it["id"] == by }

            refuse(409, "#{by} is no ask of this ledger.")
        end
    end
end
