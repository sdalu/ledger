# frozen_string_literal: true

require_relative "viewer_case"

# `viewer-status`: the probe's answer as a line and an exit status, the
# outcome rows of a viewer found down and of a reply carrying its detail
# inline, and the refusals; against a stub that answers, refuses and
# hangs past the timeout.
class ViewerStatusTest < ViewerCase
    def test_a_viewer_that_answers_is_up
        viewer(:ok) do
            assert_equal "viewer up\n", ok("viewer-status", BETA)
        end
        assert_empty rows("viewer-down", :ref)
    end

    def test_a_viewer_that_refuses_is_down_and_recorded
        viewer(:gone) do
            code, out, = cli("viewer-status", BETA)

            assert_equal 1, code
            assert_equal "viewer down (connection refused)\n", out
        end
        assert_equal [["threads", "connection refused", @beta, SESSION]],
                     rows("viewer-down", :kind, :detail, :ledger_id, :session)
    end

    def test_a_viewer_that_hangs_past_the_timeout_is_down
        viewer(:hang) do
            code, out, = cli("viewer-status", BETA)

            assert_equal 1, code
            assert_equal "viewer down (no answer within 1 s)\n", out
        end
    end

    def test_an_answer_that_is_not_ok_is_down
        viewer(:sick) do
            assert_equal 1, cli("viewer-status", BETA).first
        end
    end

    def test_every_run_asks_anew_and_records_each_finding
        viewer(:gone) do
            2.times { cli("viewer-status", BETA) }
        end
        assert_equal 2, rows("viewer-down", :id).size
    end

    def test_the_probe_off_says_unknown_and_records_nothing
        assert_equal "viewer unknown (the probe is off)\n",
                     ok("viewer-status", BETA)
        assert_equal 0, db[:outcomes].where(kind: "threads").count
    end

    def test_it_writes_no_ledger_item
        events = db[:events].count
        viewer(:gone) { cli("viewer-status", BETA, "--detail-inline") }

        assert_equal events, db[:events].count
    end

    def test_a_missing_ledger_is_refused
        assert_refused("viewer-status", "/work/none/LEDGER.md",
                       "no live ledger")
    end

    # the detail inline

    def test_a_reply_carrying_its_detail_inline_is_recorded
        viewer(:gone) do
            code, out, = cli("viewer-status", BETA, "--detail-inline")

            assert_equal 1, code
            assert_equal "viewer down (connection refused)\n", out
        end
        assert_equal [["connection refused", @beta, SESSION]],
                     rows("detail-inline", :detail, :ledger_id, :session)
        assert_equal 1, rows("viewer-down", :id).size
    end

    def test_the_detail_is_not_inline_while_the_viewer_is_up
        viewer(:ok) do
            assert_refused("viewer-status", BETA, "--detail-inline",
                           "the viewer is up")
        end
        assert_empty rows("detail-inline", :id)
    end

    def test_the_detail_is_not_inline_when_the_user_said_it_is_up
        viewer(:gone) do
            ok("viewer-status", BETA, "--up", "--quote", "the viewer is up",
               "--said-in", "the chat")
            status, _, err = cli("viewer-status", BETA, "--detail-inline")

            assert_equal 2, status
            assert_includes err, "the user said the viewer is up"
        end
        assert_empty rows("detail-inline", :id)
    end

    def test_the_detail_inline_needs_a_probe
        assert_refused("viewer-status", BETA, "--detail-inline", "is off")
    end

    def test_up_and_detail_inline_do_not_go_together
        assert_refused("viewer-status", BETA, "--up", "--detail-inline",
                       "do not go together")
    end
end
