# frozen_string_literal: true

require "ledger/thread_flags"

module Ledger
    # The flags of a ledger's tree on a Derive (ThreadFlags): `Derive.read`
    # also reads the live ledgers at the same place from the journal, and
    # `flags` answers the flags at the Derive's own time. A Derive made
    # without the journal has no twins, so raises no duplicate flag.
    module DeriveFlags
        # What `Derive.read` takes on: the twins read with it.
        module Reading
            def read(db, snapshot, now: Write.now, **)
                super.tap do |derive|
                    derive.twins = ThreadFlags.twins(db, snapshot)
                end
            end
        end

        attr_writer :twins

        def twins = @twins ||= []

        # [ThreadFlags::Flag], the Derive's own `now` (else the clock's).
        def flags
            @flags ||= ThreadFlags.read(snapshot, now: @now || Write.now,
                                                  twins:)
        end
    end

    class Derive
        include DeriveFlags

        singleton_class.prepend(DeriveFlags::Reading)
    end
end
