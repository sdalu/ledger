# frozen_string_literal: true

require "test_helper"
require "ledger_viewer/render/thread_state"

# The state of an ask as a thread's: asked and not answered is the
# session's turn (live), only an answer filed and not read is the
# user's to deal with (waiting), read or acted on is done, a replaced
# ask is dropped.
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
end
