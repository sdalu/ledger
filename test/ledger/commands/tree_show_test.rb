# frozen_string_literal: true

require_relative "tree_case"

# What `show` and its JSON say of the tree, and the check that no parent
# loops.
class TreeShowTest < TreeCase
    def setup
        super
        goal_step
        piece_new("outer", "--parent", "G1", "--next", "build it")
        piece_new("inner", "--parent", "P1", "--next", "build the part")
        ok("noticed", BETA, "a stray line", "--parent", "P2")
    end

    def test_show_names_the_parent_the_fields_and_the_children_indented
        text = ok("show", BETA, "P1")

        assert_includes text, "parent: G1\n"
        assert_includes text, "children:\n  P2 inner\n    Z1 a stray line"
    end

    def test_show_a_goal_lists_what_is_under_it
        assert_includes ok("show", BETA, "G1"), "children:\n  P1 outer\n"
    end

    def test_json_carries_the_tree_of_the_document
        rows = document["tree"].to_h { [it["id"], it] }

        assert_equal %w[G1 P1 P2 Z1], rows.keys
        assert_equal ["P1", "build the part"],
                     rows["P2"].values_at("parent", "next_step")
        assert_nil rows["G1"]["parent"]
    end

    def test_json_item_carries_its_tree
        tree = JSON.parse(ok("show", BETA, "P1", "--json"))["item"]["tree"]

        assert_equal "G1", tree["parent"]
        assert_equal %w[P2 Z1], [tree["children"].first["id"],
                                 tree["children"].first["children"][0]["id"]]
    end

    def test_json_links_leave_the_parent_edges_to_the_tree
        assert_empty document["links"]
    end

    def test_check_finds_a_loop_of_parents
        one = row_id(:pieces, 1)
        db[:links].where(from_kind: "P", from_row: one).delete
        db[:links].insert(ledger_id: @beta, kind: "parent", from_kind: "P",
                          from_row: one, to_kind: "P",
                          to_row: row_id(:pieces, 2), event_id: last_event[:id])
        status, out, = cli("check", BETA)

        assert_equal 1, status
        assert_includes out, "parent: loops through P1, P2"
    end

    def test_an_item_has_one_parent_at_most
        assert_raises(Sequel::UniqueConstraintViolation) do
            db[:links].insert(ledger_id: @beta, kind: "parent",
                              from_kind: "P", from_row: row_id(:pieces, 2),
                              to_kind: "G", to_row: row_id(:goals, 1),
                              event_id: last_event[:id])
        end
    end
end
