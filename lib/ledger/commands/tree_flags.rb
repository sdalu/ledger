# frozen_string_literal: true

require "ledger/threads_events"
require "ledger/tree_write"
require "ledger/triggers"

module Ledger
    module Commands
        # `--parent CODE`, `--next TEXT`, `--return TEXT` and `--trigger
        # SPEC`, the tree fields of an item (Tree), on a command that writes
        # one (a trigger only a piece takes, Triggers). A command
        # includes this module and nothing else: the flags are registered
        # with its others, the fields are set in the write the command
        # makes, on the item it writes (the id its block returns, else the
        # one it names with `own:`), and a parent given or changed is
        # recorded as a `threads` event once the write is done. A command
        # whose items take no parent (an ask's is the item it was filed
        # under) says `def tree_parent? = false`.
        module TreeFlags
            FLAGS = {
                parent: ["--parent CODE", "G<n>, P<n> or O<n>, the thread it " \
                                          "sits under; none takes it off"],
                next_step: ["--next TEXT", "the step to take next; '' clears " \
                                           "it"],
                return_point: ["--return TEXT", "the point to come back to; " \
                                                "'' clears it"],
                trigger: ["--trigger SPEC",
                          "a piece's trigger: #{Triggers::LIST}; '' clears it"]
            }.freeze

            private

            def values(parser)
                super
                FLAGS.each do |key, (switch, what)|
                    next if key == :parent && !tree_parent?

                    parser.on(switch, what) { |value| tree[key] = value }
                end
            end

            def tree_parent? = true

            def tree = @tree ||= {}

            # Whether a tree field was given.
            def tree? = !tree.empty?

            # The write of the command, the fields given set on the item
            # it writes and the parent's event recorded.
            def write(path, own: nil, &block)
                return super unless tree?

                result = super do |change|
                    tree_applied(change, block.call(change))
                end
                tree_record(result)
                result
            end

            # `ID` written with nothing but the tree fields given: the
            # lines the block makes of the result follow the status line's
            # place, as for any write; -> 0.
            def tree_alone(path, id, first: id)
                result = write(path, own: id) { id }
                emit(result, path, first:, lines: yield(result))
                0
            end

            # VALUE, once the fields given are set on the item it names, or
            # else the item CHANGE's `own` names.
            def tree_applied(change, value)
                id = [value, change.own].find { Tree::REF.match?(it.to_s) }
                id or refuse("--parent, --next and --return are for goals, " \
                             "pieces, questions, asks and noticed lines: " \
                             "this write is none")
                @tree_outcome = TreeWrite.new(change).apply(id, **tree)
                value
            end

            # The `threads` events of what the write gave: the parent (opened
            # for an item that had none, re-parented when it changed) and
            # the trigger armed.
            def tree_record(result)
                outcome = @tree_outcome
                return if result.dry || outcome.nil?

                parent_event(result, outcome) if outcome.event
                armed_event(result, outcome) if outcome.armed
            end

            def parent_event(result, outcome)
                event = outcome.event == :opened ? "opened" : "re-parented"
                ThreadsEvents.record(
                    mechanism: "threads", event:, ref: outcome.ref,
                    detail: "under #{outcome.parent}",
                    ledger_id: result.after.ledger_id, path: journal.path,
                    err: @err
                )
            end

            # Not inside a transaction of the caller's: its lock would make
            # the outcome's own write wait out the busy timeout.
            def armed_event(result, outcome)
                return if journal.db.in_transaction?

                ThreadsEvents.record(
                    mechanism: "triggers", event: "armed", ref: outcome.ref,
                    detail: Triggers.detail(outcome.armed,
                                            result.event[:at]),
                    ledger_id: result.after.ledger_id, path: journal.path,
                    err: @err
                )
            end
        end
    end
end
