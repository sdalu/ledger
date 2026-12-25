# frozen_string_literal: true

require_relative "viewer_case"

# `viewer-status --up --quote`: the user's word that the viewer is up,
# the quote looked for in their messages, kept for the session.
class ViewerUpTest < ViewerCase
    # the user's word that it is up

    def test_the_users_word_makes_the_viewer_up_for_the_session
        said("the viewer is up, go on")
        viewer(:gone) do
            out = ok("viewer-status", BETA, "--up", "--quote",
                     "The viewer is up")

            assert_equal "viewer up: the user's word, for this session\n", out
            code, out, = cli("viewer-status", BETA)

            assert_equal 0, code
            assert_equal "viewer up (the user's word; the probe says down: " \
                         "connection refused)\n", out
        end
    end

    def test_a_quote_the_user_did_not_write_is_warned_of
        said("something else entirely")
        code, _, err = cli("viewer-status", BETA, "--up", "--quote",
                           "the viewer is up")

        assert_equal 0, code
        assert_includes err, "in no message of the user's"
    end

    def test_said_in_names_where_it_was_said
        _, _, err = cli("viewer-status", BETA, "--up", "--quote",
                        "the viewer is up", "--said-in", "the chat")

        assert_empty err
        assert_path_exists stored
    end

    def test_up_needs_its_quote
        assert_refused("viewer-status", BETA, "--up", "--quote is required")
    end

    def test_up_needs_a_session
        ENV.delete("CLAUDE_CODE_SESSION_ID")
        assert_refused("viewer-status", BETA, "--up", "--quote", "up",
                       "no session id")
    end
end
