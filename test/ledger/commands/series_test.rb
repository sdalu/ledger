# frozen_string_literal: true

require "json"

require_relative "series_case"

# `word --series`: one word naming pieces that will await it later, filed
# once, consumed at each piece's await under a green gate stamp.
class SeriesTest < SeriesCase
    def test_a_series_is_filed_with_its_quote_and_its_words
        out = series("P1 P2", "commit,push")

        assert_includes out, "series word: commit P1 P2, push — waiting " \
                             "for P1"
        assert_equal [["commit,push", "commit P1 P2, push"]],
                     db[:series_words].select_map(%i[words quote]).uniq
        assert_equal [0, 1], db[:series_words].order(:id).select_map(:position)
    end

    def test_the_quote_is_the_users_message_when_given
        series("P1", "commit", "--quote", "go ahead and commit P1")

        assert_equal ["go ahead and commit P1"], db[:series_words]
            .select_map(:quote)
    end

    def test_filing_is_an_outcome_of_the_words_mechanism
        series("P1 P2")

        event = db[:series_words].get(:event_id)

        assert_equal [["words.series-filed", nil,
                       "series #{event}: commit; 2 pieces"]], outcomes
    end

    def green_await
        series("P1 P2", "commit,push")
        stage("a.txt", "one\ntwo\n")
        stamp
        await("P1")
    end

    def test_a_piece_awaiting_under_a_green_stamp_consumes_its_word
        out = green_await

        assert_includes out, "series word: commit given on P1"
        assert_includes decisions.last,
                        'P1: "commit" (series, commit P1 P2, push)'
        assert_equal db[:decisions].get(:id), rows.first.last
        assert_nil rows.last.last
    end

    def test_the_consumed_word_leaves_the_awaits_and_files_the_edge
        green_await

        assert_empty db[:piece_awaits].where(word: "commit").all
        assert_equal %w[led_to X P],
                     db[:links].first.values_at(:kind, :from_kind, :to_kind)
    end

    def test_the_consumption_is_an_outcome_of_the_words_mechanism
        green_await

        assert_equal ["words.series-consumed", "P1"], outcomes.last.first(2)
    end

    def test_the_consumed_word_is_the_commit_word_of_the_hooks
        series("P1")
        stage("a.txt", "one\ntwo\n")
        stamp
        await("P1")

        assert Ledger::CommitWord.given?(own, own.pieces.first)
    end

    def test_no_stamp_consumes_nothing_and_says_it_waits
        series("P1")
        stage("a.txt", "one\ntwo\n")
        out = await("P1")

        assert_includes out, "series word: commit waits for a green gate"
        assert_equal %w[commit], db[:piece_awaits].select_map(:word)
        assert_nil rows.first.last
        assert_empty decisions
    end

    def test_a_stale_stamp_consumes_nothing
        series("P1")
        stage("a.txt", "one\ntwo\n")
        stamp
        stage("a.txt", "one\ntwo\nthree\n")
        out = await("P1")

        assert_includes out, "waits for a green gate"
        assert_nil rows.first.last
        assert_equal 1, db[:piece_awaits].count
    end

    def test_a_piece_outside_the_series_is_not_consumed
        series("P2")
        stage("a.txt", "one\ntwo\n")
        stamp
        out = await("P1")

        refute_includes out, "series word"
        assert_nil rows.first.last
        assert_equal 1, db[:piece_awaits].count
        assert_empty decisions
    end

    def test_a_piece_awaiting_something_else_is_not_consumed
        series("P1")
        stage("a.txt", "one\ntwo\n")
        stamp
        out = ok("piece", @path, "P1", "--awaits", "deploy")

        refute_includes out, "series word"
        assert_nil rows.first.last
    end

    def test_each_series_row_is_consumed_once
        series("P1")
        stage("a.txt", "one\ntwo\n")
        stamp
        await("P1")
        out = await("P1")

        refute_includes out, "series word"
        assert_equal 1, decisions.size
    end
end
