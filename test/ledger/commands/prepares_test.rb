# frozen_string_literal: true

require_relative "ask_test"

# A piece does not wait on a question it prepares: `ask --by P<n>` is
# refused while P<n>'s hold names the question, `piece P<n> --hold` while
# it names one P<n> prepares; the piece builds the question instead.
class PreparesTest < AskCase
    HOLD = "waits on the user's answer to O1"

    def setup
        super
        ok("piece", BETA, "new", "--title", "Build the panel", "--route",
           "sonnet, effort: low")
    end

    def instead(at, ref)
        "have #{at} build it instead: `ledger piece PATH #{at} --builds " \
            "#{ref}`, then `ledger ask PATH #{ref} --by none`"
    end

    def test_a_hold_on_the_question_it_prepares_is_refused
        ask("--no-picture", "x", "--by", "P1")

        assert_refused("piece", BETA, "P1", "--hold", HOLD,
                       "--hold names O1, which P1 prepares (ask --by or a " \
                       "pending picture): it would wait on its own " \
                       "question; #{instead("P1", "O1")}")
        assert_nil db[:pieces].where(n: 1).get(:hold)
    end

    def test_a_question_by_a_piece_held_on_it_is_refused
        ok("piece", BETA, "P1", "--hold", HOLD)

        assert_refused("ask", BETA, *QUESTION, "--no-picture", "x", "--by",
                       "P1", "--by P1: P1 is held on O1 (\"#{HOLD}\"), it " \
                             "would wait on the question it prepares; " \
                             "#{instead("P1", "O1")}")
        assert_equal 0, db[:questions].count
    end

    def test_relinking_to_a_piece_held_on_the_question_is_refused
        ask("--no-picture", "x")
        ok("piece", BETA, "P1", "--hold", HOLD)

        assert_refused("ask", BETA, "O1", "--by", "P1",
                       "--by P1: P1 is held on O1")
        assert_nil question[:by_id]
    end

    def test_a_pending_picture_is_preparing_too
        ask("--pending", "P1")

        assert_refused("piece", BETA, "P1", "--hold", HOLD,
                       "--hold names O1, which P1 prepares")
    end

    def test_a_hold_on_another_question_or_a_piece_is_kept
        ask("--no-picture", "x", "--by", "P1")

        ok("piece", BETA, "P1", "--hold", "waits on the answer to O2")
        ok("piece", BETA, "P1", "--hold", "waits on O12")
    end

    # The piece the refusal points to: it builds the question, and may
    # then wait on the user's answer to it.
    def test_building_the_question_instead_is_accepted
        ask("--no-picture", "x", "--by", "P1")
        ok("ask", BETA, "O1", "--by", "none")
        ok("piece", BETA, "P1", "--builds", "O1", "--hold", HOLD)

        piece = db[:pieces].where(n: 1).first

        assert_equal [HOLD, piece[:id]], [piece[:hold], question[:built_by_id]]
        refute_includes cli("check", BETA)[1], "FAIL"
    end
end
