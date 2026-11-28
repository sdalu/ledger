# frozen_string_literal: true

require "open3"

require_relative "piece_test"

# What the diff tests share: a ledger at the top of a scratch git
# repository, its piece P1 verified, and the helpers that stage a file
# and read the diff held.
class DiffCase < PieceCase
    def setup
        super
        @repo = File.join(@dir, "project")
        FileUtils.mkdir_p(@repo)
        @path = File.join(@repo, "LEDGER.md")
        git("init", "-q")
        git("config", "user.name", "t")
        git("config", "user.email", "t@example.invalid")
        ok("new", @path, *GOAL)
        ok("piece", @path, *NEW, *ROUTE, *CASE, "--no-picture", "w",
           "--status", "verified", "--verified-by", "me", "--evidence", "green")
    end

    def git(*) = Open3.capture2e("git", "-C", @repo, *)
    def piece(*) = ok("piece", @path, "P1", *)
    def held = db[:piece_diffs].select_map(%i[tree repo diff size])

    def stage(name, text)
        File.write(File.join(@repo, name), text)
        git("add", name)
    end
end
