# frozen_string_literal: true

require "open3"

# Git in the scratch repository of a test, whose path is @repo.
module GitRepo
    # [output, status] of git in the scratch repository, stderr joined.
    def git(*) = Open3.capture2e("git", "-C", @repo, *)
end
