# frozen_string_literal: true

require_relative "viewer_case"

# The status line's `viewer down`: shown while the probe finds the
# viewer down, the probe kept for a short while so that a run of status
# lines asks once, and the user's word, which ends it for its session
# alone and lapses with the session.
class ViewerLineTest < ViewerCase
    MARK = "· viewer down"

    def line = ok("status", BETA)

    def test_a_viewer_that_is_down_is_marked
        viewer(:gone) do
            assert_includes line, MARK
        end
        assert_equal [["connection refused", @beta]],
                     rows("viewer-down", :detail, :ledger_id)
    end

    def test_a_viewer_that_is_up_is_not_marked
        viewer(:ok) do
            refute_includes line, MARK
        end
        assert_empty rows("viewer-down", :id)
    end

    def test_no_mark_when_the_probe_is_off
        refute_includes line, MARK
    end

    def test_a_run_of_status_lines_asks_once
        viewer(:ok) do |stub|
            3.times { line }

            assert_equal 1, stub.hits
        end
    end

    def test_a_viewer_found_down_is_recorded_once_per_probe
        viewer(:gone) do
            3.times { line }
        end
        assert_equal 1, rows("viewer-down", :id).size
    end

    def test_the_probe_is_asked_again_after_its_time
        viewer(:ok) do |stub|
            line
            age_probe(Ledger::ViewerState::TTL + 1_000)
            line

            assert_equal 2, stub.hits
        end
    end

    def test_the_probe_kept_of_another_url_is_not_believed
        viewer(:gone) { line }
        viewer(:ok) do |stub|
            refute_includes line, MARK
            assert_equal 1, stub.hits
        end
    end

    def test_the_mark_comes_after_the_freshness_clauses
        viewer(:gone) do
            assert_match(/written \d\d:\d\d · viewer down\n\z/, line)
        end
    end

    def test_a_status_json_line_carries_the_mark
        viewer(:gone) do
            assert_includes JSON.parse(ok("status", BETA, "--json"))["line"],
                            MARK
        end
    end

    # the user's word

    def test_the_users_word_ends_the_mark_for_its_session
        viewer(:gone) do
            word_up

            refute_includes line, MARK
        end
    end

    def test_the_word_of_one_session_holds_for_no_other
        viewer(:gone) do
            word_up
            ENV["CLAUDE_CODE_SESSION_ID"] = OTHER

            assert_includes line, MARK
        end
    end

    def test_the_word_lapses_when_its_session_has_been_silent_a_week
        viewer(:gone) do
            word_up
            age(stored)

            assert_includes line, MARK
        end
    end

    def test_a_new_word_removes_the_words_of_sessions_long_silent
        ENV["CLAUDE_CODE_SESSION_ID"] = OTHER
        word_up
        age(stored(OTHER))
        ENV["CLAUDE_CODE_SESSION_ID"] = SESSION
        word_up

        refute_path_exists stored(OTHER)
        assert_path_exists stored
    end

    private

    def word_up
        ok("viewer-status", BETA, "--up", "--quote", "up", "--said-in", "chat")
    end

    def age(file)
        old = Time.now - Ledger::ViewerState::STALE - 60
        File.utime(old, old, file)
    end

    # The kept probe made MS older.
    def age_probe(ms)
        file = Ledger::ViewerState.probe_file(ENV.fetch("LEDGER_JOURNAL"))
        at, rest = File.read(file).split("\t", 2)
        File.write(file, "#{Integer(at) - ms}\t#{rest}")
    end
end
