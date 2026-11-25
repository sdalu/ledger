# frozen_string_literal: true

require "test_helper"
require_relative "support/running_fixture"

# The icon of a piece out whose delegate the hooks saw: turning while it
# calls or runs a named gate, a still clock once it has been silent for
# the quiet limit, and the ledger's stamp moving with what is seen.
class RunningDelegateTest < ViewerTest
    include RunningFixture

    def test_a_delegate_seen_acting_turns_and_names_its_last_call
        out
        seen(last: 2)

        assert_equal ["running", "Delegate at work: last call Edit"],
                     head.match(RUN).captures
    end

    def test_a_gate_command_a_delegate_is_running_turns
        out
        seen(last: 30, gate: "bundle exec rake")

        assert_equal ["running", "Gate running: bundle exec rake"],
                     head.match(RUN).captures
    end

    def test_a_delegate_silent_for_the_limit_is_a_still_clock
        out
        seen(ago: 50, last: 25)

        kind, title = head.match(RUN).captures

        assert_equal "quiet", kind
        assert_match(/\AQuiet for 2[5-6] min/, title)
        assert_includes head, "M12 6v6l4 2"
    end

    def version = LedgerViewer::Ledgers.new(@journal).find(@lid).version

    def test_a_ledger_a_delegate_works_has_a_stamp_that_moves_with_its_calls
        out
        seen(last: 2)
        before = version
        seen(last: 1)

        refute_equal before, version
    end
end
