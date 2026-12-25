# frozen_string_literal: true

require_relative "commit_repo"
require_relative "../carried_world"

# word-gate with a carried word (`word --carried-by`): the decision it
# files is the user's word like any other, so the commit and the push it
# gives pass the hook, and a refused carried word gives nothing.
class CarriedGateTest < HookTest
    include CommitRepo
    include CarriedWorld

    def own_session = SESSION
    def sessions = db[:sessions]

    def gate(command)
        answer = hook("word-gate", cwd: @repo, session_id: SESSION,
                                   tool_name: "Bash",
                                   tool_input: { command: })
        answer.out && json(answer)["hookSpecificOutput"]
    end

    def refusal(command) = gate(command)["permissionDecisionReason"]

    # The command line of a carried word on PIECE.
    def carried(*argv)
        cli("word", @address, *argv, "--carried-by", CARRIER, "--message",
            MESSAGE)
    end

    def test_a_carried_push_word_allows_one_push
        piece("First", "push")
        world(words: [word("Ledger: push P1")])
        carried("P1", "--word", "push")

        assert_nil gate("git push origin main")
        assert_match(/git push needs/, refusal("git push origin main"))
    end

    def test_a_carried_commit_word_allows_a_commit
        piece("First", "commit")
        world(words: [word("Ledger: commit P1")])
        carried("P1", "--word", "commit")

        assert_nil gate("git commit -m x")
    end

    def test_a_refused_carried_word_gives_nothing
        piece("First", "push")
        world(words: [word("push P1")])
        code = Ledger::CLI.run(["word", @address, "P1", "--word", "push",
                                "--carried-by", CARRIER, "--message", MESSAGE],
                               out: StringIO.new, err: StringIO.new)

        assert_equal 2, code
        assert_match(/git push needs/, refusal("git push origin main"))
    end

    def test_a_carried_series_gives_the_commit_and_the_push
        cli("piece", @address, "new", "--title", "Land First", *PIECE)
        world(words: [word("Ledger: commit P1, push")])
        carried("--series", "P1", "--word", "commit,push")
        await_green("P1")

        assert_nil gate("git commit -m x")
        land("P1")

        assert_nil gate("git push origin main")
    end

    # The awaiting write of PIECE under a green gate.
    def await_green(piece)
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
end
