# frozen_string_literal: true

require "json"

require_relative "helper"

# `piece P<n> --doing STEP`: the step the session itself is working a
# piece out at, shown on its line, in the JSON and in the status line,
# cleared by '' and by any status but out.
class DoingTest < CommandCase
    ROUTE = ["--route", "sonnet, effort: low"].freeze
    OUT = ["--status", "out", "--session", "s1"].freeze
    VERIFIED = ["--status", "verified", "--verified-by", "me", "--evidence",
                "suite green"].freeze
    BUSY = "--doing marks a piece being worked on"

    def setup
        super
        ok("piece", BETA, "new", "--title", "Work on it", *ROUTE)
        ok("piece", BETA, "new", "--title", "The other one", *ROUTE)
    end

    def piece(target, *) = ok("piece", BETA, target, *)

    def stored = db[:pieces].where(n: 1).get(:doing)

    def test_a_step_is_stored_and_shown_on_the_line
        piece("P1", *OUT)
        out = piece("P1", "--doing", "writing the hook")

        assert_includes out, "— doing: writing the hook"
        assert_equal "writing the hook", stored
    end

    def test_the_step_may_come_with_the_claim
        out = piece("P1", *OUT, "--doing", "reading the brief")

        assert_includes out, "— doing: reading the brief"
    end

    def test_the_status_line_names_the_piece_and_its_step
        piece("P1", *OUT, "--doing", "writing the hook")

        assert_includes ok("status", BETA),
                        " · doing: P1 (writing the hook)"
    end

    def test_the_status_line_names_a_piece_back_with_its_step
        piece("P1", *OUT)
        piece("P1", "--status", "back", "--doing", "gating it")

        assert_includes ok("status", BETA), " · doing: P1 (gating it)"
    end

    def test_json_carries_the_step
        piece("P1", *OUT, "--doing", "writing the hook")
        pieces = JSON.parse(ok("show", "--json", BETA)).fetch("pieces")

        doing = pieces.map { it["doing"] }

        assert_equal ["writing the hook", nil], doing
    end

    def test_an_empty_step_clears_it
        piece("P1", *OUT, "--doing", "writing the hook")
        out = piece("P1", "--doing", "")

        refute_includes out, "doing"
        assert_nil stored
        refute_includes ok("status", BETA), "doing"
    end

    def test_a_status_change_clears_it
        piece("P1", *OUT, "--doing", "writing the hook")
        piece("P1", "--status", "back")

        assert_nil stored
    end

    def test_a_step_may_be_set_with_the_status_change
        piece("P1", *OUT)
        piece("P1", "--status", "back", "--doing", "gating it")

        assert_equal "gating it", stored
    end

    def test_a_piece_back_takes_a_step
        piece("P1", *OUT)
        piece("P1", "--status", "back")
        out = piece("P1", "--doing", "merging it")

        assert_includes out, "— doing: merging it"
    end

    def test_a_verified_piece_takes_a_step_until_it_is_committed
        piece("P1", *OUT)
        piece("P1", *VERIFIED)
        piece("P1", "--doing", "staging it")

        assert_equal "staging it", stored
        piece("P1", "--commits", "abc1234")

        assert_nil stored
        assert_refused("piece", BETA, "P1", "--doing", "again", BUSY)
    end

    def test_a_step_on_a_piece_in_any_other_state_is_refused
        assert_refused("piece", BETA, "P1", "--doing", "later", BUSY)
        %w[blocked dropped].each do |status|
            piece("P1", "--status", status)

            assert_refused("piece", BETA, "P1", "--doing", "x", BUSY)
        end
        piece("P1", "--status", "deferred", "--until", "later")

        assert_refused("piece", BETA, "P1", "--doing", "x", BUSY)
    end

    def test_a_kept_piece_takes_no_step
        piece("P1", "--route", "", "--status", "kept: by the session")

        assert_refused("piece", BETA, "P1", "--doing", "x", BUSY)
    end
end
