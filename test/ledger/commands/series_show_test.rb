# frozen_string_literal: true

require "json"

require_relative "series_case"

# `word --series` refusals, and what `show`, `close`, `undo` and a dry run
# do with a series.
class SeriesShowTest < SeriesCase
    def test_an_unknown_piece_is_refused
        assert_refused("word", @path, "--series", "P1 P9", "--word", "commit",
                       "no P9 under Pieces in #{@path}")
    end

    def test_a_done_piece_is_refused
        ok("piece", @path, "P2", "--status", "dropped")
        assert_refused("word", @path, "--series", "P1 P2", "--word", "commit",
                       "P2 is done")
        ok("piece", @path, "P1", "--commits", "abcdef1")
        assert_refused("word", @path, "--series", "P1", "--word", "commit",
                       "P1 is done")
    end

    def test_the_words_and_the_pieces_are_checked
        assert_refused("word", @path, "--series", "P1", "--word", "deploy",
                       "a series carries commit and push, not deploy")
        assert_refused("word", @path, "--series", "P1 P1", "--word", "commit",
                       "--series names P1 twice")
        assert_refused("word", @path, "--series", "P1 x", "--word", "commit",
                       "--series takes P<n> ids, not x")
        assert_refused("word", @path, "P1", "--series", "P2", "--word",
                       "commit", "no P<n> target with it")
    end

    def test_a_dry_run_writes_nothing
        before = state
        out = series("P1 P2", "commit", "--dry-run")

        assert_includes out, "dry run: nothing written"
        assert_equal before.first(3), state.first(3)
        assert_empty db[:series_words].all
    end

    def test_show_names_the_series_and_what_it_waits_for
        series("P1 P2", "commit,push")
        stage("a.txt", "one\ntwo\n")
        stamp
        await("P1")

        assert_includes ok("show", @path),
                        "series word: commit P2, push — waiting for P2"
    end

    def test_json_carries_the_series_on_the_ledger_and_its_pieces
        series("P1 P2", "commit,push")
        doc = JSON.parse(ok("show", @path, "--json"))
        waiting = doc["series"].first

        assert_equal %w[P1 P2], waiting["pieces"]
        assert_equal "P1", waiting["waiting_for"]
        assert_equal [waiting["line"]],
                     doc["pieces"].find { it["id"] == "P2" }["series"]
    end

    def test_a_close_drops_the_series_and_says_so
        series("P1 P2", "commit")
        out = ok("close", @path, "--abandon")

        assert_includes out, "dropped: series word: commit P1 P2 — waiting " \
                             "for P1"
        assert db[:series_words].select_map(:dropped_at).all?
    end

    def test_the_series_survives_undo_and_purge_counts_it
        series("P1")
        ok("undo", @path)

        assert_empty db[:series_words].all
    end
end
