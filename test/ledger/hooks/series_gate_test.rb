# frozen_string_literal: true

require_relative "commit_repo"

# word-gate with the series words of `word --series`: a commit word
# consumed at its piece's await lets a commit through like any commit
# word, and the push word of a series is spent by the push once every
# piece the series names holds a commit.
class SeriesGateTest < HookTest
    include CommitRepo

    def gate(command)
        answer = hook("word-gate", cwd: @repo, session_id: SESSION,
                                   tool_name: "Bash",
                                   tool_input: { command: })
        answer.out && json(answer)["hookSpecificOutput"]
    end

    def refusal(command) = gate(command)["permissionDecisionReason"]

    # P1 and P2 verified, awaiting nothing yet.
    def pieces(count = 2)
        %w[Alpha Beta].first(count).each do |name|
            cli("piece", @address, "new", "--title", "Land #{name}", *PIECE)
        end
    end

    def series(pieces, words)
        cli("word", @address, "--series", pieces, "--word", words)
    end

    # The awaiting write of PIECE under a green gate.
    def await(piece)
        stage_pending
        cli("gate-stamp", @repo)
        cli("piece", @address, piece, "--awaits", "commit")
        git("rm", "-q", "--cached", "pending.txt")
    end

    def land(piece)
        commit("done #{piece}")
        sha = git_out("rev-parse", "--short=7", "HEAD").chomp
        cli("piece", @address, piece, "--commits", sha)
    end

    def spent
        db[:outcomes].where(rule: "words.series-consumed")
                     .where(Sequel.like(:detail, "%: push")).select_map(:detail)
    end

    def test_a_commit_waits_until_the_series_word_is_consumed
        pieces(1)
        series("P1", "commit")

        assert_match(/git commit needs/, refusal("git commit -m x"))
        await("P1")

        assert_nil gate("git commit -m x")
    end

    def test_an_unstamped_await_leaves_the_commit_refused
        pieces(1)
        series("P1", "commit")
        stage_pending
        cli("piece", @address, "P1", "--awaits", "commit")

        assert_match(/git commit needs/, refusal("git commit -m x"))
    end

    def test_a_push_waits_for_every_commit_of_the_series
        pieces
        series("P1 P2", "commit,push")
        await("P1")
        land("P1")
        await("P2")

        assert_match(/git push needs/, refusal("git push origin main"))
        land("P2")

        assert_nil gate("git push origin main")
    end

    def test_the_push_spends_the_word_and_is_recorded
        pieces(1)
        series("P1", "commit,push")
        await("P1")
        land("P1")

        assert_nil gate("git push origin main")
        assert_match(/git push needs/, refusal("git push origin main"))
        assert_equal ["series #{db[:series_words].get(:event_id)}: push"],
                     spent
        refute_includes cli_show, "waiting for the push"
    end

    def test_a_series_without_a_push_word_gives_no_push
        pieces(1)
        series("P1", "commit")
        await("P1")
        land("P1")

        assert_match(/git push needs/, refusal("git push origin main"))
    end

    def test_a_dropped_piece_does_not_hold_the_push
        pieces
        series("P1 P2", "commit,push")
        await("P1")
        land("P1")
        cli("piece", @address, "P2", "--status", "dropped")

        assert_nil gate("git push origin main")
    end

    def cli_show
        out = StringIO.new
        Ledger::CLI.run(["show", @address], out:, err: StringIO.new)
        out.string
    end
end
