# frozen_string_literal: true

require_relative "commit_repo"

# word-gate under a standing grant (`allow`): a commit, a push or a merge
# passes without a word on a piece when the grant's own conditions hold,
# is refused when they do not, and is filed as a use of the grant. A
# ledger with no live grant keeps the rules of word_gate_test.rb.
class GrantGateCase < HookTest
    include CommitRepo

    def allow(actions = "commit,push,merge", *)
        cli("allow", @address, actions, *)
    end

    def stamp
        stage_pending
        green_gate
    end

    def head = git_out("rev-parse", "--short=7", "HEAD").chomp

    def remote!(name = "origin")
        path = File.realpath(Dir.mktmpdir("ledger-remote", @dir))
        system("git", "-C", path, "init", "-q", "--bare", exception: true)
        git("remote", "add", name, path)
        git("push", "-q", "-u", name, @base) if name == "origin"
        path
    end

    # What makes ACTION pass under the grant: -> the command.
    def ready(action, options = nil)
        case action
        when "commit" then ready_commit
        when "push" then ready_push
        else ready_merge(options)
        end
    end

    def ready_commit
        piece("Land the sort", "commit")
        stamp
        "git commit -m x"
    end

    def ready_push
        piece("Land the sort", "push")
        remote!
        commit("work")
        file("P1", [head])
        "git push"
    end

    def ready_merge(options = nil)
        piece("Land the sort", "merge")
        branch
        file("P1", landed)
        "git merge #{options || "--ff-only"} feat"
    end

    # The command the gate let through, run for real (the block, or
    # nothing when it failed), then the record hook after it.
    def went(command)
        seen
        assert_nil gate(command)
        yield if block_given?
        run_hook(command)
    end

    # A push the remote refuses: nothing reaches the tracking ref.
    def failing_push
        system("git", "-C", @repo, "push", "-q", err: File::NULL)
    end

    def uses = db[:decisions].where(note: "standing grant").select_map(:body)

    def expire = db[:grants].update(until_date: "2020-01-01")
end

# The conditions of a commit.
class GrantGateCommitTest < GrantGateCase
    def test_a_commit_passes_with_a_verified_piece_awaiting_commit_and_a_stamp
        command = ready("commit")
        allow

        assert_nil gate(command)
    end

    def test_a_commit_is_refused_without_the_gate_stamp
        piece("Land the sort", "commit")
        allow
        stage_pending

        assert_match(/commit word.*standing grant does not cover it: the/,
                     refusal("git commit -m x"))
        assert_match(/staged tree has no gate stamp\.\z/, refusal("git commit"))
    end

    def test_a_stamp_of_another_tree_does_not_count
        command = ready("commit")
        allow
        File.write(File.join(@repo, "other.txt"), "changed\n")
        git("add", "other.txt")

        assert_match(/no gate stamp/, refusal(command))
    end

    def test_a_commit_is_refused_when_no_verified_piece_awaits_commit
        piece("Land the sort", "push")
        allow
        stamp

        assert_match(/no verified piece of .* awaits commit with no commit yet/,
                     refusal("git commit -m x"))
    end

    def test_a_commit_is_refused_when_the_piece_holds_a_commit_already
        piece("Land the sort", "commit")
        file("P1", [head])
        allow
        stamp

        assert_match(/no verified piece/, refusal("git commit -m x"))
    end

    def test_only_the_staged_tree_is_covered
        ready("commit")
        allow
        ["git commit -a -m x", "git commit -am x", "git commit --amend",
         "git commit -m x a.txt", "git commit -i a.txt",
         "git commit --all -m x"].each do |command|
            assert_match(/standing grant does not cover it/, refusal(command),
                         command)
        end
    end

    def test_a_grant_that_does_not_name_the_action_leaves_the_rule_as_it_was
        ready("commit")
        allow("push")

        why = refusal("git commit -m x")

        assert_match(/\ARefused: git commit needs the user's commit word/, why)
        assert_match(/holds no commit yet\.\z/, why)
    end
end

# The conditions of a push.
class GrantGatePushTest < GrantGateCase
    def test_a_push_passes_naming_the_tracked_remote_and_branch_or_none
        ready("push")
        allow
        ["git push", "git push origin", "git push origin #{@base}",
         "git push -q origin #{@base}",
         "git -C #{@repo} push"].each do |command|
            assert_nil gate(command), command
        end
    end

    def test_a_forced_push_is_refused
        ready("push")
        allow
        ["git push --force", "git push -f", "git push --force-with-lease",
         "git push --force-with-lease=main", "git push origin +#{@base}",
         "git push -fu origin #{@base}"].each do |command|
            assert_match(/the push is forced/, refusal(command), command)
        end
    end

    def test_a_push_to_another_remote_or_branch_is_refused
        ready("push")
        remote!("other")
        allow
        ["git push other #{@base}", "git push other", "git push origin feat",
         "git push origin #{@base}:other", "git push --tags",
         "git push --delete origin #{@base}",
         "git push --all"].each do |command|
            assert_match(/standing grant does not cover it/, refusal(command),
                         command)
        end
    end

    def test_a_push_is_refused_when_a_commit_is_on_no_verified_piece
        ready("push")
        commit("stray")
        allow

        assert_includes refusal("git push"),
                        "1 commit(s) of origin/#{@base}..HEAD are recorded " \
                        "on no verified piece: #{head}"
    end

    def test_a_push_of_a_commit_on_a_piece_not_verified_is_refused
        remote!
        cli("piece", @address, "new", "--title", "Not yet", "--route",
            "sonnet, effort: low", "--no-picture", "a wording change",
            "--problem", "x", "--risk", "2/10 — a redo")
        commit("work")
        file("P1", [head])
        allow

        assert_match(/recorded on no verified piece/, refusal("git push"))
    end

    def test_a_push_with_no_tracking_branch_is_refused
        piece("Land the sort", "push")
        allow

        assert_match(/does not name the branch's tracked remote/,
                     refusal("git push"))
    end

    def test_a_push_with_nothing_to_publish_passes_and_files_nothing
        piece("Land the sort", "push")
        remote!
        allow

        assert_nil gate("git push")
        assert_empty uses
    end
end

# The conditions of a merge, and what no grant covers.
class GrantGateMergeTest < GrantGateCase
    def test_a_merge_passes_when_every_commit_is_on_a_verified_piece
        command = ready("merge")
        allow

        assert_nil gate(command)
    end

    def test_a_merge_passes_when_the_tip_tree_carries_a_stamp
        piece("Land the sort", "merge")
        branch
        git("checkout", "-q", "feat")
        green_gate
        git("checkout", "-q", @base)
        allow

        assert_nil gate("git merge --ff-only feat")
    end

    def test_a_merge_is_refused_with_neither
        piece("Land the sort", "merge")
        branch
        allow

        assert_includes refusal("git merge --ff-only feat"),
                        "2 commit(s) of HEAD..feat are recorded on no " \
                        "verified piece and the tip tree of feat has no " \
                        "gate stamp"
    end

    def test_a_merge_with_one_commit_unrecorded_is_refused
        piece("Land the sort", "merge")
        branch
        file("P1", landed.first(1))
        allow

        assert_match(/1 commit\(s\) of HEAD\.\.feat are recorded on no/,
                     refusal("git merge feat"))
    end

    def test_only_one_plain_merge_is_covered
        ready("merge")
        allow
        ["git merge --squash feat", "git merge feat other",
         "git merge -X theirs feat", "git merge -s ours feat"].each do |command|
            assert_match(/standing grant does not cover it/, refusal(command),
                         command)
        end
    end

    def test_what_a_grant_never_covers_is_no_business_of_the_gate
        ready("commit")
        allow
        ["git rebase main", "git reset --hard", "git branch -D feat",
         "git tag v1", "git status"].each { assert_nil gate(it), it }
    end
end

# A grant that was revoked, or whose last day is past, covers nothing.
class GrantGateEndedTest < GrantGateCase
    %w[commit push merge].each do |action|
        define_method("test_#{action}_passes_then_is_refused_after_a_revoke") do
            command = ready(action)
            allow
            cli("allow", @address, "--revoke")

            assert_match(/\ARefused: git #{action} needs the user's/,
                         refusal(command))
            refute_match(/standing grant/, refusal(command))
        end

        define_method("test_#{action}_is_refused_after_the_last_day") do
            command = ready(action)
            allow
            expire

            assert_match(/\ARefused: git #{action} needs the user's/,
                         refusal(command))
            refute_match(/standing grant/, refusal(command))
        end

        define_method("test_#{action}_passes_on_the_last_day") do
            command = ready(action)
            allow("commit,push,merge", "--until", Time.now.strftime("%F"))

            assert_nil gate(command)
        end
    end

    def test_a_ledger_with_no_grant_keeps_the_rule_as_it_was
        ready("commit")

        why = refusal("git commit -m x")

        assert_match(/\ARefused: git commit needs the user's commit word/, why)
        assert_match(/holds no commit yet\.\z/, why)
    end
end

# Each use is a decision by me noted `standing grant`, and the piece's
# await is spent as a word would spend it.
class GrantGateUseTest < GrantGateCase
    # The commit the gate let through, made, and what the hook said of it.
    def land(command)
        seen
        assert_nil gate(command)
        git("commit", "-q", "-m", "land the sort")
        run_hook(command)
    end

    def test_a_commit_is_filed_once_it_lands
        answer = land(ready("commit").tap { allow })

        assert_match(/recorded on P1; filed as a use of the standing grant/,
                     context(answer))
        assert_equal ["standing grant: commit P1 #{head}"], uses
    end

    def test_a_commit_that_landed_spends_the_piece
        command = ready("commit")
        allow
        land(command)

        assert_equal [head], held(1)
        assert_empty db[:piece_awaits].all
        assert_match(/git commit needs/, refusal("git commit -m again"))
    end
end

# The uses of a push, filed once it went through.
class GrantGatePushUseTest < GrantGateCase
    def test_the_gate_files_nothing
        command = ready("push")
        allow
        before = db[:events].count

        assert_nil gate(command)
        assert_equal before, db[:events].count
    end

    def test_a_push_is_filed_once_it_went_through
        command = ready("push")
        allow
        sha = head
        answer = went(command) { git("push", "-q") }

        assert_equal ["standing grant: push P1 #{sha}"], uses
        assert_equal 0, answer.status
    end

    def test_a_push_that_went_through_spends_the_piece
        command = ready("push")
        allow
        went(command) { git("push", "-q") }

        assert_empty db[:piece_awaits].all
        assert_equal [%w[X P]], db[:links].where(kind: "led_to")
                                          .select_map(%i[from_kind to_kind])
    end

    def test_a_push_git_refused_files_no_use
        command = ready("push")
        allow
        git("remote", "set-url", "origin", File.join(@dir, "nowhere"))
        answer = went(command) { failing_push }

        assert_empty uses
        assert_equal 0, answer.status
        assert_equal 1, db[:piece_awaits].count
    end

    def test_a_push_is_filed_exactly_once
        command = ready("push")
        allow
        went(command) { git("push", "-q") }
        run_hook(command)

        assert_equal 1, uses.size
    end

    def test_another_command_files_nothing_of_the_one_left
        command = ready("push")
        allow
        seen
        assert_nil gate(command)
        git("push", "-q")
        run_hook("git push origin #{@base}")

        assert_empty uses
    end
end

# The uses of a merge, filed once it landed.
class GrantGateMergeUseTest < GrantGateCase
    def test_a_merge_is_filed_once_it_went_through
        command = ready("merge")
        allow
        went(command) { git("merge", "-q", "--ff-only", "feat") }

        assert_equal ["standing grant: merge P1 #{landed.reverse.join(" ")}"],
                     uses
        assert_empty db[:piece_awaits].all
    end

    def test_a_merge_that_did_not_land_files_no_use
        command = ready("merge")
        allow
        went(command)

        assert_empty uses
    end

    def test_a_merge_on_a_stamp_names_the_tip
        piece("Land the sort", "merge")
        branch
        git("checkout", "-q", "feat")
        green_gate
        git("checkout", "-q", @base)
        allow
        command = "git merge --ff-only feat"
        went(command) { git("merge", "-q", "--ff-only", "feat") }

        assert_equal ["standing grant: merge #{landed.last}"], uses
    end

    def test_a_merge_the_words_let_through_is_filed_too
        command = ready("merge", "--no-ff --no-edit")
        piece("Other work", "commit")
        cli("word", @address, "P2", "--word", "commit")
        allow
        went(command) { git("merge", "-q", "--no-ff", "--no-edit", "feat") }

        assert_equal ["standing grant: merge P1 #{landed.reverse.join(" ")}"],
                     uses
        assert_empty awaits(1)
    end

    def test_a_merge_with_no_other_word_is_filed_once_it_landed
        command = ready("merge", "--no-ff --no-edit")
        allow
        went(command) { git("merge", "-q", "--no-ff", "--no-edit", "feat") }

        assert_equal ["standing grant: merge P1 #{landed.reverse.join(" ")}"],
                     uses
        assert_empty db[:piece_awaits].all
    end

    def test_a_merge_the_words_let_through_that_did_not_land_files_no_use
        command = ready("merge", "--no-ff --no-edit")
        piece("Other work", "commit")
        cli("word", @address, "P2", "--word", "commit")
        allow
        went(command)

        assert_empty uses
        assert_equal 1, awaits(1).size
    end

    def awaits(n) = db[:piece_awaits].where(piece_id: piece_id(n)).all

    def test_a_use_that_cannot_be_filed_is_told_on_stderr
        command = ready("push")
        allow
        answer = went(command) do
            git("push", "-q")
            cli("allow", @address, "--revoke")
        end

        assert_empty uses
        assert_equal 1, answer.status
        assert_match(/could not be filed/, answer.err)
    end

    def test_a_command_refused_files_nothing
        ready("push")
        allow
        before = db[:decisions].count

        assert_match(/the push is forced/,
                     refusal("git push && git push --force"))
        run_hook("git push && git push --force")
        assert_equal before, db[:decisions].count
    end

    def test_a_use_is_no_word
        command = ready("push")
        allow
        went(command) { git("push", "-q") }
        snap = Ledger::Snapshot.read(db, db[:ledgers].get(:id))

        refute Ledger::CommitWord.given?(snap, snap.pieces.first,
                                         Ledger::CommitWord::MERGE)
    end
end
