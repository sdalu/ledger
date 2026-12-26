# frozen_string_literal: true

require_relative "commit_repo"

# word-gate: a merge that lands commits waits for the user's commit word
# or merge word on a piece that holds no commit yet.
class WordGateMergeTest < HookTest
    include CommitRepo

    def test_a_merge_is_refused_with_no_word
        piece("First", "merge")
        branch

        assert_match(/git merge needs the user's commit or merge word/,
                     refusal("git merge --no-ff feat"))
    end

    def test_an_unspent_merge_word_lets_a_merge_through
        piece("First", "merge")
        branch
        cli("word", @address, "P1", "--word", "merge")

        assert_nil gate("git merge --no-ff feat")
    end

    def test_a_merge_word_is_spent_once_the_piece_holds_a_commit
        piece("First", "merge")
        branch
        cli("word", @address, "P1", "--word", "merge")
        file("P1", landed)

        assert_match(/git merge needs/, refusal("git merge --no-ff feat"))
    end

    def test_the_merge_commit_recorded_by_the_hook_spends_the_merge_word
        piece("First", "merge")
        branch
        cli("word", @address, "P1", "--word", "merge")
        seen
        git("merge", "-q", "--no-ff", "-m", "merge feat", "feat")
        run_hook("git merge --no-ff feat")

        assert_equal 3, held(1).size
        more

        assert_match(/git merge needs/, refusal("git merge --no-ff more"))
    end

    # A branch with one more commit to land, the base branch left alone.
    def more
        git("checkout", "-q", "-b", "more")
        commit("fourth")
        git("checkout", "-q", @base)
    end

    def test_a_merge_word_lets_no_commit_through
        piece("First", "merge")
        cli("word", @address, "P1", "--word", "merge")

        assert_match(/git commit needs the user's commit word/,
                     refusal("git commit -m x"))
    end

    def test_a_merge_needs_nothing_staged_to_be_awaited
        piece("First", "merge")

        assert_equal [["merge", nil]], derive_awaits("P1")
        assert_empty db[:piece_diffs].all
    end

    def derive_awaits(piece)
        id = piece_id(piece.delete_prefix("P").to_i)
        db[:piece_awaits].where(piece_id: id).select_map(%i[word what])
    end
end
