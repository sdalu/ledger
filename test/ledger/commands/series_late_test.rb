# frozen_string_literal: true

require_relative "series_case"

# `word --series` filed after its pieces already await commit: the word is
# consumed by the filing, under a green gate stamp, and waits without one.
class SeriesLateTest < SeriesCase
    # Both pieces await commit on the tree staged; STAMPED gates it first.
    def await_both(stamped:)
        stage("a.txt", "one\ntwo\n")
        stamp if stamped
        await("P1")
        await("P2")
    end

    def test_a_series_filed_late_consumes_both_pieces_under_a_green_stamp
        await_both(stamped: true)
        out = series("P1 P2")

        assert_equal 2, out.scan("series word: commit given on").length
        assert_equal 2, decisions.size
        assert_equal 2, rows.count(&:last)
    end

    def test_the_consumed_words_leave_the_awaits
        await_both(stamped: true)
        series("P1 P2")

        assert_empty db[:piece_awaits].where(word: "commit").all
    end

    def test_each_consumption_is_an_outcome_of_the_words_mechanism
        await_both(stamped: true)
        series("P1 P2")
        consumed = outcomes.select { it[0].end_with?("consumed") }
        refs = consumed.map { it[1] }

        assert_equal %w[P1 P2], refs
    end

    def test_a_series_filed_late_waits_for_a_green_gate_without_a_stamp
        await_both(stamped: false)
        out = series("P1 P2")

        assert_equal 2, out.scan("commit waits for a green gate").length
        assert_empty decisions
        assert_equal 2, db[:piece_awaits].where(word: "commit").count
        assert_nil rows.first.last
    end
end
