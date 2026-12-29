# frozen_string_literal: true

require "test_helper"
require_relative "support/thread_readings"

# What each node of the threads page says it waits on: the unsettled
# `after` of a piece in flight and the unsettled `by` of an open
# question, as the RAID line's Dependencies read them.
class ThreadsWaitsTest < Minitest::Test
    include ThreadReadings

    Nodes = LedgerViewer::Render::ThreadsNodes

    # The `waits` of each node of the tree of `rows`, by id.
    def waits(**rows)
        Nodes.of(tree_of(**rows)).to_h { [it[:id], it[:waits]] }
    end

    def test_a_piece_waits_on_the_pieces_it_is_after
        at = waits(pieces: [piece("P1"), piece("P2", after: ["P1"]),
                            piece("P3", after: %w[P1 P2])])

        assert_equal [[], ["P1"], %w[P1 P2]], at.values_at("P1", "P2", "P3")
    end

    def test_a_settled_piece_is_not_waited_on
        at = waits(pieces: [piece("P1", "verified", settled: true),
                            piece("P2", after: %w[P1 P3]), piece("P3")])

        assert_equal ["P3"], at["P2"]
    end

    def test_a_question_waits_on_the_piece_that_answers_it
        at = waits(pieces: [piece("P1")], questions: [question("O1", by: "P1")])

        assert_equal ["P1"], at["O1"]
    end

    def test_a_question_whose_piece_is_settled_or_none_waits_on_nothing
        at = waits(pieces: [piece("P1", "verified", settled: true)],
                   questions: [question("O1", by: "P1"), question("O2")])

        assert_equal [[], []], at.values_at("O1", "O2")
    end

    def test_a_settled_piece_waits_on_nothing
        at = waits(pieces: [piece("P1"),
                            piece("P2", "verified", after: ["P1"],
                                                    settled: true)])

        assert_empty at["P2"]
    end

    def test_a_piece_waits_on_the_open_question_it_builds
        at = waits(pieces: [piece("P1", builds: [{ "question" => "O1" }])],
                   questions: [question("O1")])

        assert_equal ["O1"], at["P1"]
    end

    def test_a_piece_waits_on_nothing_once_its_question_is_answered
        at = waits(pieces: [piece("P1", builds: [{ "question" => "O1" }])],
                   closed: [question("O1")])

        assert_empty at["P1"]
    end
end
