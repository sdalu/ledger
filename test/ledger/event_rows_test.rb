# frozen_string_literal: true

require_relative "helper"

# The writes of one ledger, asked through EventRows by every reader of a
# ledger's history: only that ledger's rows, in event order, and the
# table filter never sends SQLite through the table-wide index.
class EventRowsTest < JournalTest
    OTHER = "/work/beta/LEDGER.md"

    def setup
        super
        @other = @journal.create_ledger(OTHER, project: "beta")
        write("piece", []) { piece(it) }
        Ledger::Write.run(@journal, OTHER, "piece", []) { piece(it) }
        write("piece", []) { piece(it, title: "again") }
    end

    def test_a_ledger_reads_its_own_rows_in_event_order
        rows = Ledger::EventRows.of(db, @ledger[:id]).select_map(:event_id)
        own = db[:events].where(ledger_id: @ledger[:id]).select_map(:id)

        refute_empty rows
        assert_equal rows.sort, rows
        assert_empty rows - own
    end

    def test_the_tables_cut_the_rows_down
        assert_empty Ledger::EventRows.of(db, @ledger[:id], "questions").all
        assert_equal 2, Ledger::EventRows.of(db, @ledger[:id], %w[pieces])
                                         .count
    end

    def test_the_tables_filter_leaves_the_ledgers_events_to_lead
        plan = db.fetch("EXPLAIN QUERY PLAN " \
                        "#{Ledger::EventRows.of(db, 1, "pieces").sql}")
                 .map(:detail)

        assert plan.any? { it.include?("event_rows_event_id_index") },
               "plan: #{plan.inspect}"
        refute plan.any? { it.include?("event_rows_tbl_row_id_index") },
               "plan: #{plan.inspect}"
    end
end
