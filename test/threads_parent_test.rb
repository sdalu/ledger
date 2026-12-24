# frozen_string_literal: true

require "test_helper"
require_relative "support/thread_readings"

# Which goal a piece or a question hangs under: the goal its criteria
# belong to, else the first goal.
class ThreadsParentTest < Minitest::Test
    include ThreadReadings

    GOALS = [{ "id" => "G1", "title" => "one", "done" => false },
             { "id" => "G2", "title" => "two", "done" => false }].freeze
    OWNER = { "D2" => "G2" }.freeze

    def test_a_piece_goes_under_the_goal_its_criterion_belongs_to
        pieces = [piece("P1", for: %w[D1]), piece("P2", for: %w[D2]),
                  piece("P3")]
        tree = Tree.new(reading(goals: GOALS, pieces:), criterion_goal: OWNER)

        assert_equal(%w[G1 G2 G1], %w[P1 P2 P3].map { tree[it].parent })
    end

    def test_a_question_goes_under_the_goal_of_its_criterion_or_its_piece
        questions = [question("O1", see: %w[F1 D2]), question("O2", by: "P1"),
                     question("O3")]
        tree = Tree.new(reading(goals: GOALS, questions:,
                                pieces: [piece("P1", for: %w[D2])]),
                        criterion_goal: OWNER)

        assert_equal(%w[G2 G2 G1], %w[O1 O2 O3].map { tree[it].parent })
    end

    def test_with_no_criterion_owning_its_goal_everything_is_under_the_first
        pieces = [piece("P1", for: %w[D2])]
        tree = tree_of(goals: GOALS, pieces:, questions: [question("O1")])

        assert_equal(%w[G1 G1], %w[P1 O1].map { tree[it].parent })
    end
end
