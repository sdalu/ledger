# frozen_string_literal: true

require "test_helper"
require_relative "support/thread_readings"
require_relative "support/threads_flags_fixture"
require_relative "support/threads_page"

# The flags the ledger raises on a thread: the node carries them.
class ThreadsFlagsTest < Minitest::Test
    include ThreadReadings

    FLAG = { "rule" => "side-goals", "text" => "4 side goals: split" }.freeze

    def test_a_node_carries_the_flags_the_ledger_holds
        tree = tree_of(pieces: [piece("P1"), piece("P2")],
                       tree: [fields("P1").merge("flags" => [FLAG])])

        assert_equal [{ rule: "side-goals", text: "4 side goals: split" }],
                     tree.flags_of("P1")
        assert_equal [], tree.flags_of("P2")
    end

    def test_a_ledger_without_a_flags_field_has_none
        tree = Tree.new(reading(pieces: [piece("P1")],
                                tree: [{ "id" => "P1", "parent" => nil,
                                         "next_step" => nil,
                                         "return_point" => nil }]))

        assert_equal [], tree.flags_of("P1")
    end
end

# The same through the whole app, on the flags fixture's ledger.
class ThreadsFlagsPageTest < ViewerTest
    include ThreadsPageSupport

    def threads_fixture = ThreadsFlagsFixture

    def flags
        document["nodes"].to_h { [it["id"], it["flags"]] }
                         .reject { |_, list| list.empty? }
                         .transform_values { |list| list.map { it["rule"] } }
    end

    def test_the_page_data_carries_each_rule_on_its_item
        assert_equal({ "Z1" => ["unopened-untouched"],
                       "P13" => ["thread-untouched"],
                       "P12" => ["kept-no-evidence"],
                       "G2" => %w[side-goals duplicate-goal] }
                         .sort.to_h, flags.sort.to_h)
    end

    def test_a_flag_carries_the_words_of_what_to_do
        text = document["nodes"].find { it["id"] == "G2" }["flags"]
                                .find { it["rule"] == "side-goals" }["text"]

        assert_includes text, "4 side goals"
        assert_includes text, "split"
    end

    def test_the_page_has_a_place_for_the_list_of_flags
        assert_includes page, "data-flags"
    end

    def test_the_page_draws_nothing_itself_of_the_clock
        first = document

        assert_equal first, document
    end

    def test_the_page_records_no_flag_row
        page

        assert_empty(outcomes.select { it.first == "threads.flagged" })
    end
end

# A ledger the thread rules flag nothing in marks nothing of theirs (the
# kept piece with no evidence carries the tree's own flag, and no other).
class ThreadsNoFlagsPageTest < ViewerTest
    include ThreadsPageSupport

    def test_no_node_carries_a_flag_of_the_thread_rules
        rules = document["nodes"].flat_map { it["flags"] }
                                 .map { it["rule"] }

        assert_equal ["kept-no-evidence"], rules
    end
end
