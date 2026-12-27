# frozen_string_literal: true

require "test_helper"
require_relative "support/running_fixture"

# The delegate the hooks saw on a piece out, moved from the card's running
# icon to the pane (GET /l/ID/pane/ITEM): a line under Where it stands
# beside the route, at work with its last call, or quiet and for how long.
class PaneDelegateTest < ViewerTest
    include RunningFixture

    def facts
        sign_in
        https "/l/#{@lid}/pane/P1"
        last_response.body[%r{<dl class="thr-facts">.*?</dl>}m]
    end

    def delegate = facts[%r{<dt>Delegate</dt><dd>(.*?)</dd>}m, 1]

    def test_a_delegate_at_work_says_its_last_call
        out
        seen(last: 1, tool: "Edit")

        assert_equal "at work: last call Edit", delegate
    end

    def test_a_delegate_silent_past_the_limit_says_how_long
        out
        seen(ago: 30, last: 20)

        assert_match(/\AQuiet for \d+ min: no delegate call\z/, delegate)
    end

    def test_it_stands_beside_the_route
        out
        seen

        assert_operator facts.index("<dt>Route</dt>"), :<,
                        facts.index("<dt>Delegate</dt>")
    end

    def test_a_piece_nobody_works_has_no_delegate_line
        assert_nil delegate
        out

        assert_nil delegate
    end
end
