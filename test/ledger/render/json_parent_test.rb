# frozen_string_literal: true

require_relative "json_test"

# The tree's parent of every item in the export: the id of the item it
# sits under, null for none, on goals, pieces, questions, asks and
# noticed lines, after the item's id.
class JsonParentTest < JsonCase
    LISTS = %i[goals pieces questions closed_questions asks].freeze

    def test_every_item_carries_its_parent
        nested

        assert_equal [nil, "G1", "G1"], parents(:pieces)
        assert_equal [nil], parents(:goals)
        assert_equal ["P2"], parents(:questions)
        assert_equal ["P2"], parents(:asks)
    end

    def test_a_noticed_line_carries_its_parent_too
        nested

        assert_equal [{ id: "Z1", parent: "P2", line: "- a stray file" }],
                     document[:noticed_items]
    end

    def test_a_kept_noticed_line_carries_the_users_reason
        nested
        write("keep", [], at: T0 + (11 * MINUTE)) do |change|
            change.update(:noticed, 1, kept_why: "the release needs it")
        end

        assert_equal [{ id: "Z1", parent: "P2", line: "- a stray file",
                        kept_why: "the release needs it" }],
                     document[:noticed_items]
    end

    def test_the_parent_comes_right_after_the_id
        build

        LISTS.each do |list|
            document[list].each { assert_equal %i[id parent], it.keys.first(2) }
        end
    end

    def test_the_parent_is_the_trees_own
        nested
        tree = document[:tree].to_h { [it[:id], it[:parent]] }

        found = items(:goals, :pieces, :asks, :noticed_items)

        assert_equal(found.map { tree[it[:id]] }, found.map { it[:parent] })
    end

    def test_the_noticed_lines_stay_plain_words
        build

        assert_equal ["- a stray file"], document[:noticed]
    end

    private

    def nested
        build
        write("parent", [], at: T0 + (10 * MINUTE)) { nest(it) }
    end

    def parents(list) = document[list].map { it[:parent] }

    def items(*lists) = document.values_at(*lists).flatten

    # P2 and P3 under G1, O1 and the noticed line and an ask under P2.
    def nest(change)
        change.insert(:asks, n: change.next_id("U"), title: "ask", quote: "q",
                             asked_at: T0, under_kind: "P", under_id: 2)
        [2, 3].each { edge(change, "P", it, "G", 1) }
        edge(change, "O", 1, "P", 2)
        edge(change, "Z", 1, "P", 2)
    end

    def edge(change, from, from_row, to, to_row)
        change.insert(:links, kind: "parent", from_kind: from, from_row:,
                              to_kind: to, to_row:)
    end
end
