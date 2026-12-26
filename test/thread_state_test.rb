# frozen_string_literal: true

require "test_helper"
require "ledger_viewer/render/thread_state"

# The state of an ask as a thread's: asked and not answered is the
# session's turn (live), only an answer filed and not read is the
# user's to deal with (waiting), read or acted on is done, a replaced
# ask is dropped. A kept piece is done with evidence and live without,
# its why-line "kept: REASON" either way.
class ThreadStateTest < Minitest::Test
    State = LedgerViewer::Render::ThreadState

    def of(state, **more) = State.of_ask({ "state" => state, **more })

    def test_an_ask_asked_and_not_answered_is_live
        assert_equal [:live, "the session's turn"], of("asked")
    end

    def test_an_ask_answered_and_not_read_is_waiting
        assert_equal [:waiting, "answer unread"], of("answered")
    end

    def test_an_ask_read_is_done
        assert_equal [:done, "read"], of("read")
    end

    def test_an_ask_acted_on_is_done
        assert_equal [:done, "acted on"], of("acted-on")
    end

    def test_a_superseded_ask_is_dropped
        assert_equal [:dropped, "superseded by U7"],
                     of("superseded", "superseded_by" => "U7")
    end

    def test_only_one_state_of_an_ask_waits
        waits = %w[asked answered read acted-on].select do |state|
            of(state).first == :waiting
        end

        assert_equal %w[answered], waits
    end

    def kept(**more)
        State.of_piece({ "status" => "kept", "kept_reason" => "held",
                         "awaits" => [], **more })
    end

    def test_a_kept_piece_with_evidence_is_done_and_says_why
        assert_equal [:done, "kept: held"], kept("evidence" => "seen")
    end

    def test_a_kept_piece_without_evidence_is_live_and_says_why
        assert_equal [:live, "kept: held"], kept
        assert_equal [:live, "kept: held"], kept("evidence" => " \n")
    end

    def test_only_a_kept_piece_without_evidence_is_unproven
        assert State.unproven?("status" => "kept")
        refute State.unproven?("status" => "kept", "evidence" => "seen")
        refute State.unproven?("status" => "verified")
    end

    def test_every_state_has_its_words_in_the_legend
        assert_equal LedgerViewer::Render::ThreadsTree::STATES,
                     State::MEANING.keys
    end
end
