# frozen_string_literal: true

require "ledger/tree"

module Ledger
    # What a parent given to an item is checked against (TreeWrite mixes
    # it in): the code is a goal, piece or question of this ledger; it is
    # not the item or anything below it; it is not given up; and, for a
    # thread opened under it, it carries a next step to come back to.
    module TreeParent
        # The items a child is opened under only once they carry a next
        # step to come back to: the threads, not the asks and noticed
        # lines a session files in passing.
        OPENED = %w[G P O].freeze

        private

        # [letter, row] of the parent TEXT names in this ledger.
        def parent_row(text)
            match = Tree::REF.match(text)
            unless match && Tree::PARENTS.include?(match[:kind])
                raise Refused, "--parent takes G<n>, P<n>, O<n> or none, " \
                               "not #{text.inspect}"
            end
            [match[:kind], @change.resolve(text).last]
        rescue Unknown
            raise Refused, "--parent #{text}: no such item in this ledger"
        end

        # The rules a new parent TEXT keeps for the item REF of KIND.
        def refuse_parent!(kind, ref, (letter, target), text)
            snapshot = Snapshot.read(@db, @change.ledger_id)
            refuse_loop!(ref, text, Tree.read(snapshot))
            refuse_gone!(letter, target, text)
            return unless OPENED.include?(kind)
            return if Tree.next_step(snapshot, text)

            raise Refused.new("give #{text} a next step first: --next",
                              rule: "tree-next")
        end

        def refuse_loop!(ref, text, entries)
            chain = Tree.above(entries, text)
            return unless chain.include?(ref)

            raise Refused.new("--parent #{text} would put #{ref} under " \
                              "itself (#{[ref, *chain.reverse].join(" > ")})",
                              rule: "tree-loop")
        end

        def refuse_gone!(letter, target, text)
            return unless letter == "P" && Tree::GONE.include?(target[:status])

            raise Refused.new("#{text} is #{target[:status]}: no thread is " \
                              "opened under it", rule: "tree-gone")
        end
    end
end
