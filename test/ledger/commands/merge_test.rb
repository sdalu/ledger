# frozen_string_literal: true

require_relative "merge_case"

# `merge`: a piece or a question folded into another, in one write, what
# hung from it moved to the target.
class MergeTest < MergeCase
    def test_a_piece_is_merged_with_its_children_and_asks_moved
        out = ok("merge", BETA, "P2", "--into", "P1")

        assert_equal "merged: P2 into P1", out.lines.first.chomp
        assert_equal "P1", under("P3")
        assert_equal [row_id(:pieces, 1)],
                     asks_under("P", row_id(:pieces, 1)).select_map(:under_id)
        assert_empty asks_under("P", row_id(:pieces, 2))
    end

    def test_the_merged_piece_is_obsolete_by_the_target
        ok("merge", BETA, "P2", "--into", "P1")

        row = piece_row(2)

        assert_equal "obsolete", row[:status]
        assert_equal row_id(:pieces, 1), row[:obsoleted_by_id]
        assert_equal "planned", piece_row(1)[:status]
        assert_match(/obsoleted by P1/, ok("show", BETA, "P2"))
    end

    def test_the_pieces_waiting_after_it_wait_after_the_target
        piece_new("waiter", "--after", "P2")
        ok("merge", BETA, "P2", "--into", "P1")

        assert_equal [row_id(:pieces, 1)],
                     db[:piece_links].where(kind: "after").select_map(:after_id)
    end

    def test_a_piece_merge_is_one_write_and_undo_restores_it
        before = snapshot
        count = events
        ok("merge", BETA, "P2", "--into", "P1")

        assert_equal count + 1, events
        assert_equal "merge", last_event[:command]
        ok("undo", BETA)

        assert_equal before, snapshot
        assert_equal "P2", under("P3")
    end

    def test_the_event_is_recorded_after_the_write
        ok("merge", BETA, "P2", "--into", "P1")

        assert_equal [["P2", "into P1"]], merged_rows
        assert_includes threads_rows.map(&:first), "threads.merged"
    end

    def test_a_dry_run_writes_and_records_nothing
        count = events
        ok("merge", BETA, "P2", "--into", "P1", "--dry-run")

        assert_equal count, events
        assert_empty merged_rows
        assert_equal "planned", piece_row(2)[:status]
    end

    def test_an_item_is_not_merged_into_itself
        assert_refused("merge", BETA, "P2", "--into", "P2", "into itself")
    end

    def test_an_item_is_not_merged_into_a_descendant
        assert_refused("merge", BETA, "P2", "--into", "P3", "is below P2")
    end

    def test_a_code_of_another_ledger_is_refused
        assert_refused("merge", BETA, "P2", "--into", "P9", "never crosses")
        assert_refused("merge", BETA, "P2", "--into",
                       "/work/alpha/LEDGER.md:P1", "never crosses")
        assert_refused("merge", BETA, "P9", "--into", "P1", "never crosses")
    end

    def test_a_piece_and_a_question_do_not_merge
        assert_refused("merge", BETA, "P2", "--into", "O1", "not of one kind")
        assert_refused("merge", BETA, "G1", "--into", "P1", "P<n> or O<n>")
    end

    def test_a_done_piece_is_not_merged
        ok("piece", BETA, "P2", "--status", "verified", "--evidence", "ran",
           "--verified-by", "me")

        assert_refused("merge", BETA, "P2", "--into", "P1", "is verified")
    end

    def test_a_piece_out_or_dropped_is_not_merged
        piece_new("gone")
        ok("piece", BETA, "P4", "--status", "dropped")

        assert_refused("merge", BETA, "P4", "--into", "P1", "is dropped")
        assert_refused("merge", BETA, "P2", "--into", "P4", "is dropped")
    end

    def test_an_answered_question_is_not_merged
        ok("merge", BETA, "O2", "--into", "O1")

        assert_refused("merge", BETA, "O2", "--into", "O1", "is answered")
        assert_refused("merge", BETA, "O1", "--into", "O2", "is answered")
    end

    def test_into_is_required
        assert_refused("merge", BETA, "P2", "--into is required")
    end
end
