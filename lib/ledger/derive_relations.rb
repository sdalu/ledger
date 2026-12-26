# frozen_string_literal: true

require "ledger/relations"

module Ledger
    # The relations of a ledger on a Derive (docs/journal.md, section 1,
    # `ledger_relations`): `Derive.read` also reads them from the journal,
    # and `relations` answers a Relations::View, empty for a Derive made
    # without the journal.
    module DeriveRelations
        # What `Derive.read` takes on: the relations read with it.
        module Reading
            def read(db, snapshot, now: Write.now, **)
                super.tap do |derive|
                    derive.relations = Relations.read(db, snapshot)
                end
            end
        end

        attr_writer :relations

        def relations = @relations ||= Relations::NONE
    end

    class Derive
        include DeriveRelations

        singleton_class.prepend(DeriveRelations::Reading)
    end
end
