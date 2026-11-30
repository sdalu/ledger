# frozen_string_literal: true

require "open3"

require_relative "ledger_fixture"

# The ledger of a piece awaiting its commit word over a repository of the
# test's own, and the card the page draws for it: what the commit-diff
# tests share.
module StagedCard
    include LedgerFixture

    PIECE = ["new", "--title", "Fix the reorder", "--route",
             "sonnet, effort: low", "--status", "verified",
             "--verified-by", "me", "--evidence", "suite green",
             "--problem", "the fix is not committed",
             "--risk", "2/10 — the fix waits", "--no-picture", "wording",
             "--awaits", "commit", "--scope",
             "commit = fix the order in a.txt; docs in b.txt"].freeze

    def setup
        super
        @repo = File.join(@dir, "gamma")
        FileUtils.mkdir_p(File.dirname(@ledger))
        # made before the repository, so it starts with no diff: with one,
        # an empty index would refuse the commit word
        ledger("piece", *PIECE)
        git("init", "-q")
        git("config", "user.name", "t")
        git("config", "user.email", "t@example.invalid")
    end

    def git(*) = Open3.capture2e("git", "-C", @repo, *)

    def stage(name, text)
        File.binwrite(File.join(@repo, name), text)
        git("add", name)
    end

    def card
        sign_in
        https "/l/#{@lid}"
        last_response.body[%r{<li[^>]* id="p-P1".*?</section>}m]
    end

    def awaiting = ledger("piece", "P1", "--diff")

    def second
        ledger("piece", *PIECE.map { it == "Fix the reorder" ? "Second" : it })
    end

    def page
        sign_in
        https "/l/#{@lid}"
        last_response.body
    end
end
