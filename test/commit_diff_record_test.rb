# frozen_string_literal: true

require "open3"

require "test_helper"
require_relative "support/ledger_fixture"

# A piece whose commits landed keeps its stored diff on its record row,
# labelled with the commit ids; a piece awaiting its word is unchanged.
class CommitDiffRecordTest < ViewerTest
    include LedgerFixture

    PIECE = ["new", "--title", "Fix the reorder", "--route",
             "sonnet, effort: low", "--status", "verified",
             "--verified-by", "me", "--evidence", "suite green",
             "--problem", "the fix is not committed",
             "--risk", "2/10 — the fix waits", "--no-picture", "wording",
             "--scope", "commit = fix the order in a.txt"].freeze

    def setup
        super
        @repo = File.join(@dir, "gamma")
        FileUtils.mkdir_p(File.dirname(@ledger))
        ledger("piece", *PIECE, "--awaits", "commit")
        git("init", "-q")
        git("config", "user.name", "t")
        git("config", "user.email", "t@example.invalid")
    end

    def git(*) = Open3.capture2e("git", "-C", @repo, *)

    def stage(name, text)
        File.binwrite(File.join(@repo, name), text)
        git("add", name)
    end

    def page
        sign_in
        https "/l/#{@lid}"
        last_response.body
    end

    def record(html) = html[%r{<li[^>]* id="piece-P1".*?</li>}m].to_s

    # the stored diff, then the commits landing and the word gone
    def land(lines = 1)
        stage("a.txt", "x\n" * lines)
        ledger("piece", "P1", "--diff")
        ledger("piece", "P1", "--commits", "a1b2c3d,e4f5a6b",
               "--awaits", "", "--scope", "")
    end

    def test_a_committed_piece_draws_its_diff_labelled_with_its_hashes
        land
        html = record(page)

        assert_includes html, "Diff of a1b2c3d, e4f5a6b:"
        assert_includes html, '<span class="diff-line is-add">+x</span>'
        refute_includes html, "Staged diff"
        refute_includes html, "The gate last passed"
    end

    def test_a_large_committed_diff_stays_folded
        land(70)
        html = record(page)

        assert_includes html, '<details class="diff-file"><summary>'
        refute_match(/<details[^>]* open/, html)
    end

    def test_a_committed_piece_without_a_diff_draws_none
        ledger("piece", "P1", "--commits", "a1b2c3d",
               "--awaits", "", "--scope", "")

        refute_includes record(page), "commit-diff"
    end

    def test_a_piece_awaiting_commit_is_unchanged
        stage("a.txt", "one\n")
        ledger("piece", "P1", "--diff")
        html = page

        assert_includes html, "Staged diff:"
        refute_includes record(html), "Diff of"
    end
end
