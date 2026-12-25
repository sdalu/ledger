# frozen_string_literal: true

require "ledger/tree"
require "ledger/triggers_fire"
require "ledger/triggers_history"

module Ledger
    module Triggers
        # One trigger as it stands: the item's `id` (a piece), its `spec`
        # (a Spec), its `state` (:armed, :fired, :picked, :folded) and the
        # times in ms it was armed, fired and picked (nil for none).
        Entry = Data.define(:id, :spec, :state, :armed_at, :fired_at,
                            :picked_at) do
            # The words the outcome rows carry: the trigger and when it was
            # armed, which tells one arming of the same text from another.
            def detail = Triggers.detail(spec.text, armed_at)
        end

        # What the journal says of each trigger of a ledger: it has fired
        # when the event it names has happened since it was armed (the
        # event that wrote its text) while its piece is parked, been
        # picked when the piece left `deferred` after that, and folded when
        # it fired more than FOLD_MS ago and nobody picked it. Derived at
        # each read from the events and the sessions seen, never stored.
        class Reader
            include Fire

            FOLD_MS = 86_400_000

            def initialize(db, snapshot, now: Write.now)
                @db = db
                @snapshot = snapshot
                @now = now
                @history = History.new(db, snapshot.ledger_id)
            end

            # {id => Entry} of every item whose `tree` row holds a trigger.
            def call
                rows = @snapshot.tree.select { it[:trigger] }
                return {} if rows.empty?

                ids = Tree.ids(@snapshot)
                rows.to_h do |row|
                    id = ids.fetch([row[:item_kind], row[:item_id]])
                    [id, entry(id, row)]
                end
            end

            private

            def entry(id, row)
                spec = Triggers.parse(row[:trigger])
                armed = armed(row)
                fired = fired(spec, armed)
                picked = fired && picked(row, fired)
                fired = nil unless picked || parked?(row)
                Entry.new(id:, spec:, state: state(fired, picked),
                          armed_at: armed.at, fired_at: fired,
                          picked_at: picked)
            end

            # A trigger fires for a piece that is parked: one that is not,
            # and never left parking after the event, has nothing to take up.
            def parked?(row)
                piece = @snapshot.pieces.find { it[:id] == row[:item_id] }
                piece && piece[:status] == "deferred"
            end

            def state(fired, picked)
                return :armed unless fired
                return :picked if picked

                @now - fired >= FOLD_MS ? :folded : :fired
            end

            # The change that wrote the row's trigger text: the last one that
            # made it so; the row's own time when no event names it.
            def armed(row)
                text = row[:trigger]
                made = @history.changes("tree", row[:id]).select do |change|
                    change.after&.fetch("trigger") == text &&
                        change.before&.fetch("trigger") != text
                end
                made.last || History::Change.new(0, row[:touched_at], nil, nil,
                                                 nil)
            end

            # When the piece of a trigger that fired at FIRED left
            # `deferred`.
            def picked(row, fired)
                return unless row[:item_kind] == "P"

                @history.changes("pieces", row[:item_id]).find do |change|
                    change.at >= fired && left?(change)
                end&.at
            end

            def left?(change)
                change.before&.fetch("status") == "deferred" &&
                    change.after && change.after["status"] != "deferred"
            end
        end
    end
end
