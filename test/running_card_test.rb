# frozen_string_literal: true

require "test_helper"
require_relative "support/running_fixture"

# The icon beside a piece's status when it is being worked on: turning
# for the session's own step (`--doing`), a running gate or a delegate
# seen acting; a still clock once a delegate on a piece out has been
# silent for the quiet limit; nothing on a piece nobody works.
class RunningCardTest < ViewerTest
    include RunningFixture

    def test_a_planned_piece_has_no_icon
        refute_match RUN, head
    end

    def test_a_piece_out_with_nothing_seen_has_none
        out

        refute_match RUN, head
    end

    def test_the_sessions_own_step_turns_and_names_the_step
        out
        ledger("piece", "P1", "--doing", "writing the <hook>")
        kind, title = head.match(RUN).captures

        assert_equal "running", kind
        assert_equal "Working on it: writing the &lt;hook&gt;", title
    end

    def test_the_step_clears_with_the_piece_going_back
        out
        ledger("piece", "P1", "--doing", "writing the hook")
        ledger("piece", "P1", "--status", "back", "--handback")

        refute_match RUN, head
    end

    def test_a_gate_running_on_the_piece_turns
        out
        ledger("piece", "P1", "--gate", "unit: running")

        assert_equal ["running", "Gate running: unit"], head.match(RUN).captures
        ledger("piece", "P1", "--gate", "unit: passed")

        refute_match RUN, head
    end

    def test_a_piece_back_shows_the_step_the_session_works_it_at
        out
        ledger("piece", "P1", "--status", "back")
        ledger("piece", "P1", "--doing", "merging the worktree")

        assert_equal ["running", "Working on it: merging the worktree"],
                     head.match(RUN).captures
    end

    def test_a_verified_piece_awaiting_its_commit_word_shows_it_on_its_card
        awaiting_commit
        ledger("piece", "P1", "--doing", "staging the diff")

        assert_equal ["running", "Working on it: staging the diff"],
                     word_head.match(RUN).captures
    end

    def test_the_icon_turns_only_without_reduced_motion
        css = File.read(File.expand_path("../public/viewer.css", __dir__))
        block = css[/\.run \{.*?\n  \}\n/m]

        spin = block[/is-running > \.icon \{.*?\n    \}/m]

        assert_includes spin, "animation: spin"
        assert_includes spin, "@media (prefers-reduced-motion: reduce) " \
                              "{ animation: none; }"
    end
end
