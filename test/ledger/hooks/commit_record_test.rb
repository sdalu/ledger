# frozen_string_literal: true

require_relative "commit_repo"

# commit-record: a HEAD that moved in a repository, seen by a Bash
# command naming git, puts the commits on the piece whose commit word
# the session filed, else on the one piece awaiting commit.
class CommitRecordTest < HookTest
    include CommitRepo

    def test_a_fast_forward_of_two_commits_goes_on_the_piece_given_its_word
        piece("Wait for deploy", "deploy")
        piece("Land the sort", "commit")
        cli("word", @address, "P2", "--word", "commit")
        branch
        seen
        answer = merge

        assert_equal landed, held(2)
        assert_equal 2, landed.size
        assert_empty held(1)
        assert_includes context(answer), "recorded on P2"
    end

    def test_a_piece_awaiting_commit_alone_takes_them_without_a_word
        piece("Land the sort", "commit")
        branch
        seen
        merge

        assert_equal landed, held(1)
    end

    def test_a_word_of_another_session_does_not_pick_the_piece
        piece("Land the sort", "commit")
        piece("Land the other", "commit")
        word_by("s-other", "P1")
        branch
        seen
        answer = merge

        assert_empty held(1)
        assert_equal landed, held(2)
        assert_includes context(answer), "recorded on P2"
    end
end

# A commit a piece already holds is not attached again.
class CommitRecordHeldTest < HookTest
    include CommitRepo

    def test_a_commit_the_session_filed_itself_spends_no_other_word
        piece("Land the sort", "commit")
        piece("Land the other", "commit")
        word_by(SESSION, "P1")
        word_by(SESSION, "P2")
        seen
        sha = commit_filed("P1")
        answer = run_hook("git commit -m second")

        assert_equal [sha], held(1)
        assert_empty held(2)
        assert_nil answer.out
    end

    # A commit made and filed on PIECE as one command does; -> its id.
    def commit_filed(piece)
        commit("second")
        sha = git_out("rev-parse", "--short=7", "HEAD").chomp
        cli("piece", @address, piece, "--commits", sha)
        sha
    end

    def test_a_held_commit_is_left_out_of_a_landing_of_several
        piece("Land the sort", "commit")
        branch
        seen
        cli("piece", @address, "P1", "--commits", landed.first)
        merge

        assert_equal landed, held(1)
    end
end
