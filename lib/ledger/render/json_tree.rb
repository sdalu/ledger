# frozen_string_literal: true

require "ledger/tree"

module Ledger
    module Render
        class Json
            # The tree fields of every item written (Tree), in the order
            # they were first written: the id, the id it sits under, its
            # next step and return point, the time it was last written and
            # its trigger (Triggers; null for none): the text, its state
            # (armed, fired, picked, folded) and the times it was armed,
            # fired and picked; the thread flags it carries (ThreadFlags),
            # `[{rule, text}]`, empty for none.
            class TreeRows
                # TRIGGERS: {id => Triggers::Entry}; FLAGS: [Flag].
                def initialize(snapshot, triggers = {}, flags = [])
                    @snapshot = snapshot
                    @triggers = triggers
                    @flags = flags.group_by(&:ref)
                end

                def call = Tree.read(@snapshot).values.map { row(it) }

                # ENTRY as its object.
                def row(entry)
                    { id: entry.id, parent: entry.parent,
                      next_step: entry.next_step,
                      return_point: entry.return_point,
                      touched_at: Json.time(entry.touched_at),
                      trigger: trigger(@triggers[entry.id]),
                      flags: flags(entry.id) }
                end

                def flags(id)
                    @flags.fetch(id, []).map do |flag|
                        { rule: flag.rule, text: flag.text }
                    end
                end

                def trigger(entry)
                    return unless entry

                    { spec: entry.spec.text, state: entry.state.to_s,
                      armed_at: Json.time(entry.armed_at),
                      fired_at: Json.time(entry.fired_at),
                      picked_at: Json.time(entry.picked_at) }
                end
            end
        end
    end
end
