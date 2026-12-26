# frozen_string_literal: true

require_relative "helper"

# `piece P<n> --hold WHY` naming a piece that is verified: it has settled
# only once its change has landed, or when it awaits no commit or merge.
class HoldLandingTest < CommandCase
    ROUTE = ["--route", "sonnet, effort: low"].freeze
    DONE = ["--status", "verified", "--verified-by", "me", "--evidence",
            "ran it"].freeze

    def setup
        super
        ok("piece", BETA, "new", "--title", "Wait for it", *ROUTE)
        ok("piece", BETA, "new", "--title", "The other one", *ROUTE)
    end

    def piece(target, *) = ok("piece", BETA, target, *)

    def status_line = ok("status", BETA)

    AWAIT = ["--awaits", "merge", "--problem", "not landed", "--risk",
             "2/10 — a small change", "--no-picture", "a wording change"].freeze

    def test_a_verified_piece_awaiting_a_merge_word_with_no_commit_holds
        piece("P2", *DONE, *AWAIT)
        out = piece("P1", "--hold", "waits for P2")

        assert_includes out, "— held: waits for P2"
        refute_includes out, "hold released"
        assert_includes status_line, "held: P1 (waits for P2)"
    end

    def test_the_commit_the_piece_holds_releases_it
        piece("P2", *DONE, *AWAIT)
        piece("P1", "--hold", "waits for P2")
        piece("P2", "--commits", "a1b2c3d")

        refute_includes status_line, "held:"
    end

    def test_a_hold_released_on_write_says_so_and_why
        piece("P2", *DONE)
        out = piece("P1", "--hold", "waits for P2")

        assert_includes out, "hold released: P2 is verified"
        refute_includes out, "— held:"
    end

    def test_a_hold_that_stays_prints_no_release_line
        out = piece("P1", "--hold", "waits for P2")

        refute_includes out, "hold released"
    end
end
