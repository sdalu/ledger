# frozen_string_literal: true

require_relative "under_case"

# What `show`, the JSON export, `check` and `purge` say of a ledger's
# relations.
class UnderShownTest < UnderCase
    def test_show_names_the_parent_and_the_related_in_its_head
        ok("under", BETA, "#{GAMMA}:G1", "--related", DELTA)
        head = ok("show", BETA).lines.first(4)

        assert_equal ["# Ledger (format 2)\n", "\n"], head.first(2)
        assert_equal "under: L#{@gamma} #{GAMMA} G1 \"Build the thing\"\n",
                     head[2]
        assert_equal "related: L#{@delta} #{DELTA}\n", head[3]
    end

    def test_show_of_a_ledger_alone_is_unchanged
        refute_includes ok("show", BETA), "under:"
        refute_includes ok("show", BETA), "related:"
    end

    def test_the_export_carries_the_parent_and_the_related
        ok("under", BETA, "#{GAMMA}:G1", "--related", DELTA)
        link = { "id" => @gamma, "address" => GAMMA, "closed" => false,
                 "goal" => "G1", "goal_title" => "Build the thing",
                 "goal_done" => false }

        assert_equal link, header(BETA)["parent"]
        related = header(BETA)["related"].map { |link| link["id"] }

        assert_equal [@delta], related
        assert_empty header(BETA)["children"]
    end

    def test_the_export_of_the_parent_carries_its_children
        ok("under", BETA, "#{GAMMA}:G1")
        children = header(GAMMA)["children"]

        assert_nil header(GAMMA)["parent"]
        ends = children.map { |link| link.values_at("id", "goal") }

        assert_equal [[@beta, "G1"]], ends
    end

    def test_the_index_carries_them_too
        ok("under", BETA, GAMMA)
        write("noticed", []) { nil }
        index = Ledger::Read.index(@journal)
        entry = index[:ledgers].find { it[:id] == @beta }

        assert_equal GAMMA, entry[:parent][:address]
        assert_empty entry[:related]
    end

    def test_a_ledger_with_no_relation_exports_nulls_and_empty_lists
        assert_nil header(BETA)["parent"]
        assert_equal [[], []], header(BETA).values_at("related", "children")
    end

    def test_check_flags_a_parent_closed_since
        ok("under", BETA, GAMMA)
        refute_includes ok("check", BETA), "(closed)"
        close_ledger(GAMMA)
        out = ok("check", BETA)

        assert_includes out, "parent-closed"
        assert_includes out, "L#{@gamma} #{GAMMA} (closed)"
    end

    def test_a_parent_closed_flag_never_fails_a_check
        ok("under", BETA, GAMMA)
        close_ledger(GAMMA)

        assert_equal 0, cli("check", BETA).first
    end

    def test_purging_a_ledger_takes_the_links_that_point_at_it
        ok("under", BETA, GAMMA)
        ok("under", BETA, "--related", DELTA)
        close_ledger(DELTA)
        ok("purge", "L#{@delta}", "--confirmed")

        assert_equal [["parent", @gamma, nil]], relations
    end
end
