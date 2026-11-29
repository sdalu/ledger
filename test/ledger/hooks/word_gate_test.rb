# frozen_string_literal: true

require_relative "commit_repo"
require "ledger/hooks/push_word"

# word-gate: in the main session, git commit and git merge in a project
# with a live ledger wait for the user's commit word on a piece.
class WordGateTest < HookTest
    include CommitRepo

    def gate(command, cwd: @repo, **extra)
        answer = hook("word-gate", cwd:, session_id: SESSION,
                                   tool_name: "Bash",
                                   tool_input: { command: }, **extra)
        answer.out && json(answer)["hookSpecificOutput"]
    end

    def refusal(command, **) = gate(command, **)["permissionDecisionReason"]

    def file(piece, shas)
        cli("piece", @address, piece, "--commits", shas.join(","))
    end

    def test_a_commit_without_a_word_is_refused_in_one_sentence
        piece("Land the sort", "commit")
        out = gate("git commit -m x")

        assert_equal "deny", out["permissionDecision"]
        assert_match(/\ARefused: git commit needs the user's commit word/,
                     out["permissionDecisionReason"])
        assert_equal 1, out["permissionDecisionReason"].scan(/\.\z/).size
    end

    def test_a_commit_with_an_unspent_word_passes
        piece("Land the sort", "commit")
        cli("word", @address, "P1", "--word", "commit")

        assert_nil gate("git commit -m x")
    end

    def test_a_word_whose_piece_holds_commits_is_spent
        piece("Land the sort", "commit")
        cli("word", @address, "P1", "--word", "commit")
        file("P1", [git_out("rev-parse", "--short=7", "HEAD").chomp])

        assert_match(/git commit needs/, refusal("git commit -m x"))
    end

    def test_launchers_and_shells_are_read_through
        piece("Land the sort", "commit")
        ["nice -n 5 git commit -m x", "timeout 9 git -C #{@repo} commit",
         "env A=1 git commit", "/opt/bin/low-priority git commit -m x",
         "sh -c 'git add a && git commit -m x'",
         "echo hi; git --no-pager commit"].each do |command|
            assert_match(/git commit needs/, refusal(command), command)
        end
    end

    def test_other_git_commands_pass
        piece("Land the sort", "commit")

        assert_nil gate("git status")
        assert_nil gate("git log --oneline")
        assert_nil gate("echo git commit")
        assert_nil gate("git commit-tree HEAD")
    end

    def test_a_merge_needs_an_unspent_commit_word
        piece("First", "commit")
        branch

        assert_match(/git merge needs/, refusal("git merge --ff-only feat"))
        cli("word", @address, "P1", "--word", "commit")

        assert_nil gate("git merge --ff-only feat")
    end

    def test_a_merge_after_the_commits_are_filed_is_refused
        piece("First", "commit")
        branch
        cli("word", @address, "P1", "--word", "commit")
        file("P1", landed)

        assert_match(/git merge needs/, refusal("git merge feat"))
    end

    def test_a_merge_with_nothing_to_land_passes
        piece("First", "commit")

        assert_nil gate("git merge --ff-only #{@base}")
    end

    def test_a_push_without_a_push_word_is_refused
        piece("First", "push")

        assert_match(/git push needs the user's push word/,
                     refusal("git push origin main"))
    end

    def test_a_push_word_allows_one_push_and_a_second_is_refused
        piece("First", "push")
        cli("word", @address, "P1", "--word", "push")

        assert_nil gate("git push origin main")
        assert_match(/git push needs/, refusal("nice git push"))
    end

    def test_a_commit_word_is_no_push_word
        piece("First", "commit")
        cli("word", @address, "P1", "--word", "commit")

        assert_match(/git push needs/, refusal("git push"))
    end

    def test_no_live_ledger_passes_silently
        piece("First", "commit")
        other = File.realpath(Dir.mktmpdir("no-ledger", @dir))

        assert_nil gate("git commit -m x", cwd: other)
    end

    def test_a_delegate_passes
        piece("First", "commit")

        assert_nil gate("git commit -m x", agent_id: "a1", agent_type: "x")
        assert_match(/git commit needs/, refusal("git commit", agent_id: ""))
    end
end

# The push word is spent once for each remote.
class WordGatePushRemoteTest < HookTest
    include CommitRepo

    PushWord = Ledger::Hooks::PushWord

    def gate(command)
        answer = hook("word-gate", cwd: @repo, session_id: SESSION,
                                   tool_name: "Bash",
                                   tool_input: { command: })
        answer.out && json(answer)["hookSpecificOutput"]
    end

    def word
        piece("First", "push")
        cli("word", @address, "P1", "--word", "push")
    end

    def test_two_remotes_take_one_push_word_each_once
        word

        assert_nil gate("git push origin main")
        assert_nil gate("git push backup main")
        assert_match(/last push to backup/,
                     gate("git push backup main")["permissionDecisionReason"])
        assert_match(/last push to origin/,
                     gate("git push origin")["permissionDecisionReason"])
    end

    def test_no_remote_named_is_the_branch_remote_else_origin
        word
        git("config", "branch.#{@base}.remote", "backup")

        assert_nil gate("git push")
        assert_match(/last push to backup/,
                     gate("git push backup")["permissionDecisionReason"])
        assert_nil gate("git push origin")
    end

    def test_options_do_not_pass_for_the_remote
        word

        assert_nil gate("git push --force -o ci.skip backup main")
        assert_match(/last push to backup/,
                     gate("git push backup")["permissionDecisionReason"])
    end

    def recorded
        PushWord.entries.map { it[1] }.sort
    end

    def test_one_command_pushing_two_remotes_passes_and_records_both
        word

        assert_nil gate("git push origin master && git push backup master")
        assert_equal %w[backup origin], recorded
    end

    def test_a_denied_command_records_nothing
        word
        gate("git push backup master")
        reason = gate("git push origin master && git push backup master")

        assert_match(/last push to backup/, reason["permissionDecisionReason"])
        assert_equal %w[backup], recorded
    end

    def test_two_pushes_to_one_remote_in_one_command_are_refused
        word

        out = gate("git push origin && git push origin")

        assert_match(/last push to origin/, out["permissionDecisionReason"])
        assert_empty recorded
    end

    def test_a_new_word_frees_a_remote_again
        word
        gate("git push origin")
        piece("Second", "push")
        sleep 0.01
        cli("word", @address, "P2", "--word", "push")

        assert_nil gate("git push origin")
    end

    def test_a_line_of_the_old_format_counts_for_every_remote
        word
        top = Ledger::Hooks::PushWord.top(@repo)
        File.write(Ledger::Hooks::PushWord.memory,
                   "#{top}\t#{Ledger::Write.now + 60_000}\n")

        assert_match(/last push to origin/,
                     gate("git push origin")["permissionDecisionReason"])
        assert_match(/last push to backup/,
                     gate("git push backup")["permissionDecisionReason"])
    end
end
