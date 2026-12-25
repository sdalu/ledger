# frozen_string_literal: true

require "ledger/triggers"

module Ledger
    # The triggers of a ledger's parked pieces on a Derive (docs/journal.md,
    # section 1, The trigger): `Derive.read` also reads them from the
    # journal, and `triggers` answers {id => Triggers::Entry}, empty for a
    # Derive made without them.
    module DeriveTriggers
        # What `Derive.read` takes on: the triggers read with it.
        module Reading
            def read(db, snapshot, now: Write.now, **)
                super.tap do |derive|
                    derive.triggers = Triggers.read(db, snapshot, now:)
                end
            end
        end

        attr_writer :triggers

        def triggers = @triggers ||= {}
    end

    class Derive
        include DeriveTriggers

        singleton_class.prepend(DeriveTriggers::Reading)
    end
end
