# frozen_string_literal: true

# The journal's clock set back, for the tests of what a page says about
# the age of a wait.
module PastClock
    HOUR = 3_600_000

    # The journal's clock HOURS before now while the block writes.
    def at(hours, &)
        moment = Ledger::Write.now - (hours * HOUR)
        clock = Ledger::Write.method(:now)
        Ledger::Write.define_singleton_method(:now) { moment }
        yield
    ensure
        Ledger::Write.define_singleton_method(:now, clock)
    end
end
