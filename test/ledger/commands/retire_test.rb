# frozen_string_literal: true

require_relative "expiry_case"

# `retire`: a fact or noticed line out of the live lists, kept in the
# history and in `show --all`.
class RetireTest < ExpiryCase
    def test_retire_takes_a_fact_out_of_the_live_views
        ok("fact", BETA, "a — b")
        out = ok("retire", BETA, "F1", "--why", "no longer true")

        assert_equal "retired: F1", out.lines.first.chomp
        assert_empty facts
        refute_includes ok("show", BETA), "F1"
        assert_equal "no longer true", db[:facts].get(:retired_why)
    end

    def test_show_all_keeps_it_marked
        ok("fact", BETA, "a — b")
        ok("retire", BETA, "F1", "--why", "no longer true")
        mark = "[retired E#{db[:events].max(:id)}: no longer true]"

        assert_includes ok("show", BETA, "--all"), "- F1: a — b #{mark}"
        assert_includes ok("show", BETA, "F1"), "why: no longer true"
    end

    def test_retire_a_noticed_line
        ok("noticed", BETA, "a side thing")
        ok("retire", BETA, "Z#{noticed_id}", "--why", "done elsewhere")

        assert_empty doc["noticed"]
        assert_includes ok("show", BETA, "--all"), "a side thing"
    end

    def test_retire_is_an_event_that_undo_and_restore_take_back
        ok("fact", BETA, "a — b")
        ok("retire", BETA, "F1", "--why", "w")
        ok("undo", BETA)
        assert_equal %w[F1], facts
        ok("retire", BETA, "F1", "--why", "w")
        ok("restore", BETA, "--to", "E#{db[:events].max(:id) - 1}")

        assert_equal %w[F1], facts
    end

    def test_retire_refusals
        ok("fact", BETA, "a — b")
        assert_refused("retire", BETA, "F1", "--why is required")
        assert_refused("retire", BETA, "F1", "--why", " ", "--why is empty")
        assert_refused("retire", BETA, "C1", "--why", "w", "the target is F<n>")
        assert_refused("retire", BETA, "F7", "--why", "w", "F7 is not")
        assert_refused("retire", BETA, "Z7", "--why", "w", "Z7 is not")
    end

    def test_a_retired_line_is_not_retired_again
        ok("fact", BETA, "a — b")
        ok("retire", BETA, "F1", "--why", "w")

        assert_refused("retire", BETA, "F1", "--why", "again",
                       "F1 is already out of the live list")
    end
end

# What the other readers do with a line that is retired.
class RetireReadersTest < ExpiryCase
    def test_a_reference_to_a_retired_fact_is_kept
        ok("fact", BETA, "a — b")
        ok("decide", BETA, "take it", "--by", "me", "--rests-on", "F1")
        ok("retire", BETA, "F1", "--why", "w")

        assert_includes doc["links"], { "kind" => "rests_on", "from" => "X1",
                                        "to" => "F1" }
        assert_includes doc["refs"].keys, "F1"
        assert_equal 0, cli("check", BETA)[0]
    end

    def test_check_ignores_a_retired_line_s_codes
        db[:facts].insert(ledger_id: @beta, n: 1, text: "uses W1 elsewhere",
                          pointer: "a note")
        refute_equal 0, cli("check", BETA)[0]
        ok("retire", BETA, "F1", "--why", "w")

        assert_equal 0, cli("check", BETA)[0]
    end

    def test_a_close_carries_the_live_noticed_lines_only
        ok("noticed", BETA, "kept")
        ok("noticed", BETA, "gone")
        gone = db[:noticed].where(line: "- gone").get(:id)
        ok("retire", BETA, "Z#{gone}", "--why", "w")
        ok("criterion", BETA, "D1", "--met", "done")
        ok("piece", BETA, "P1", "--status", "dropped")
        out = ok("close", BETA)

        assert_includes out, "- kept"
        refute_includes out, "- gone"
    end
end
