# frozen_string_literal: true

require_relative "helper"

# `piece P<n> --uncommits SHA[,SHA...]`: commits taken off a piece again,
# each as held, refused when not held, undone by `undo`.
class UncommitsTest < CommandCase
    FIRST = "a1b2c3d"
    SECOND = "e4f5a6b"

    def setup
        super
        ok("piece", BETA, "new", "--title", "Try the sort", "--route",
           "sonnet, effort: low", "--status", "verified", "--verified-by",
           "me", "--evidence", "suite green", "--no-picture",
           "a wording change", "--awaits", "commit", "--problem",
           "the sort is not committed", "--risk", "2/10 — a small change")
    end

    def piece(*) = ok("piece", BETA, "P1", *)
    def held = db[:piece_commits].order(:position).select_map(:sha)
    def final = cli("check", "--final", BETA)[1]

    def test_only_the_ids_named_are_removed
        piece("--commits", "#{FIRST},#{SECOND}")
        out = piece("--uncommits", FIRST.upcase)

        assert_equal [SECOND], held
        assert_includes out, "— commits: #{SECOND}"
    end

    def test_an_id_not_held_is_refused_and_nothing_is_removed
        piece("--commits", FIRST)

        assert_refused("piece", BETA, "P1", "--uncommits", "#{FIRST},#{SECOND}",
                       "--uncommits #{SECOND}: not held")
        assert_equal [FIRST], held
    end

    def test_a_bad_id_is_refused
        assert_refused("piece", BETA, "P1", "--uncommits", "xyz",
                       "--uncommits xyz: 7 to 40 hex digits")
    end

    def test_both_flags_in_one_write_are_refused
        assert_refused("piece", BETA, "P1", "--commits", FIRST, "--uncommits",
                       FIRST, "one write each")
    end

    def test_the_write_is_undone
        piece("--commits", "#{FIRST},#{SECOND}")
        piece("--uncommits", FIRST)
        ok("undo", BETA)

        assert_equal [FIRST, SECOND], held
    end

    def test_the_commit_word_is_unspent_again_without_commits
        ok("word", BETA, "P1", "--word", "commit")
        piece("--commits", FIRST)
        piece("--uncommits", FIRST)

        assert_empty held
        assert_includes final, "warn final-commits -- P1 given its commit " \
                               "word, no commit"
    end
end
