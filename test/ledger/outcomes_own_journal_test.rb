# frozen_string_literal: true

require_relative "helper"
require "ledger/outcomes"
require "support/ledger_commands"

# A command's outcome rows go to the journal the command writes, never
# to the one LEDGER_JOURNAL names: here the environment names ANOTHER
# journal, migrated and holding ledgers of the same ids, where a row
# written to the wrong file would be accepted.
class OutcomesOwnJournalTest < JournalTest
    BETA = "/work/beta/LEDGER.md"
    GOAL = ["--goal", "build the thing now", "--title", "Build the thing",
            "--short", "build it", "--date", "2026-11-20"].freeze
    QUESTION = ["Which?", "--title", "Which one", "--problem", "p", "--risk",
                "2/10 — r", "--choices",
                "A = one; slow | B = two; slow", "--recommend", "A, simple",
                "--no-picture", "w"].freeze
    HOUR_MS = 3_600_000

    def setup
        super
        @other = Ledger::Journal.open(File.join(@dir, "other", "journal.db"))
        [ADDRESS, BETA].each { @other.create_ledger(it, project: "other") }
        ENV["LEDGER_JOURNAL"] = @other.path
        lent("new", BETA, *GOAL)
        @beta = db[:ledgers].where(place: "/work/beta").get(:id)
    end

    def teardown
        @other.close
        super
    end

    def lent(word, *argv) = LedgerCommands.run(@journal, word, *argv)

    def test_a_close_summary_goes_to_the_journal_the_close_wrote
        lent("decide", BETA, "serif first", "--by", "me")
        lent("criterion", BETA, "D1", "--met", "seen")
        lent("close", BETA)

        assert_equal [["close-summary", @beta]],
                     db[:outcomes].select_map(%i[rule ledger_id])
        assert_equal 0, @other.db[:outcomes].count
    end

    def test_a_refused_close_s_final_rows_go_to_the_journal_it_wrote
        assert_raises(Ledger::Refused) { lent("close", BETA) }

        assert_includes db[:outcomes].select_map(:rule), "final"
        assert_equal 0, @other.db[:outcomes].count
    end

    # O1 pictured an hour ago, then its detail reworded: stale.
    def stale_question
        lent("ask", BETA, *QUESTION)
        file = File.join(@dir, "a.png")
        File.binwrite(file, "\x89PNG\r\nA".b)
        lent("mockup", BETA, file, "--question", "O1")
        db[:events].where(ledger_id: @beta).update(at: Sequel[:at] - HOUR_MS)
        lent("edit", BETA, "O1", "--text", "Which, now?")
    end

    def test_a_flag_goes_to_the_journal_the_check_read
        stale_question
        lent("check", BETA)

        assert_equal [%w[flag_on pictures-fresh]],
                     db[:outcomes].exclude(kind: "threads")
                                  .select_map(%i[kind rule])
        assert_equal 0, @other.db[:outcomes].count
    end

    def test_a_refusal_goes_to_the_journal_it_was_recorded_for
        error = Ledger::Refused.new("no", rule: "x")
        Ledger::Commands::RefusalOutcomes.new([BETA], path: @journal.path,
                                                      err: nil).record(error)

        assert_equal [["refusal", "x", @beta]],
                     db[:outcomes].select_map(%i[kind rule ledger_id])
        assert_equal 0, @other.db[:outcomes].count
    end
end
