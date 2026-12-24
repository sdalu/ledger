# frozen_string_literal: true

require "test_helper"
require_relative "support/thread_readings"

# The state each kind of item gets as a thread, derived from its own
# status and never stored: the words a piece waits for, its status, the
# evidence of a kept one, whether a question is answered, a goal done.
class ThreadsStateTest < Minitest::Test
    include ThreadReadings

    COMMIT = [{ "word" => "commit", "what" => "" }].freeze

    def piece_state(status, **)
        state_of("P1", pieces: [piece("P1", status,
                                      **)])
    end

    def test_a_deferred_piece_is_parked_with_its_condition
        node = tree_of(pieces: [piece("P1", "deferred",
                                      until: "the map")])["P1"]

        assert_equal :parked, node.state
        assert_equal "deferred until the map", node.reason
    end

    def test_a_piece_awaiting_a_word_is_waiting_whatever_its_status
        %w[planned out back verified kept].each do |status|
            row = piece("P1", status, awaits: COMMIT, kept_reason: "x")
            node = tree_of(pieces: [row])["P1"]

            assert_equal :waiting, node.state, status
            assert_equal "waits for your commit", node.reason
        end
    end

    def test_a_blocked_piece_is_waiting
        assert_equal :waiting, piece_state("blocked")
    end

    def test_a_verified_piece_awaiting_nothing_is_done
        assert_equal :done, piece_state("verified")
    end

    def test_a_dropped_or_obsolete_piece_is_dropped
        assert_equal(%i[dropped dropped],
                     %w[dropped obsolete].map { piece_state(it) })
    end

    def test_a_planned_piece_is_unopened_and_out_or_back_is_live
        assert_equal(%i[unopened live live],
                     %w[planned out back].map { piece_state(it) })
    end

    def test_a_kept_piece_is_done_with_evidence_else_live
        kept = { kept_reason: "held" }

        assert_equal :done, piece_state("kept", evidence: "seen", **kept)
        assert_equal :live, piece_state("kept", **kept)
        assert_equal :live, piece_state("kept", evidence: " ", **kept)
    end

    def test_an_open_question_is_waiting_and_an_answered_one_done
        assert_equal :waiting, state_of("O1", questions: [question("O1")])
        assert_equal :done, state_of("O2", closed: [question("O2")])
    end

    def test_a_goal_is_live_until_marked_done
        goals = [goal("G1"), goal("G2", done: true)]

        assert_equal %i[live done], tree_of(goals:).nodes.map(&:state)
    end

    def test_the_state_word_is_the_states_name
        assert_equal "waiting", tree_of(pieces: [piece("P1", "blocked")])["P1"]
            .word
    end

    def test_a_noticed_line_is_unopened_under_the_first_goal
        facts = Tree::Facts.new(noticed: [["Z3", "- a stray line"]], times: {},
                                here: nil)
        node = Tree.new(reading, facts)["Z3"]

        assert_equal [:unopened, "a stray line", "G1"],
                     [node.state, node.title, node.parent]
    end

    def test_the_next_step_is_the_doing_line_else_the_plan
        both = piece("P1", "out", doing: "step one", plan: "the plan")
        plan = piece("P2", plan: "just the plan")
        tree = tree_of(pieces: [both, plan, piece("P3", plan: "  ")])

        assert_equal(["step one", "just the plan", nil],
                     %w[P1 P2 P3].map { tree[it].next_step })
    end
end
