# frozen_string_literal: true

require "test_helper"
require_relative "support/thread_readings"
require_relative "support/threads_page"
require_relative "support/threads_triggers_fixture"

# A parked thread's trigger on the threads page: the node carries the
# trigger the ledger holds.
class ThreadsTriggersTest < Minitest::Test
    include ThreadReadings

    FIRED = 1_798_113_600_000

    def test_a_node_carries_its_trigger_with_the_time_of_its_state
        tree = tree_of(pieces: [piece("P1", "deferred"), piece("P2")],
                       tree: [fields("P1", trigger: trigger("commit",
                                                            "fired"))])

        assert_equal({ spec: "commit", state: "fired", at: FIRED },
                     tree.trigger_of("P1"))
        assert_nil tree.trigger_of("P2")
    end

    def test_an_armed_trigger_is_told_by_its_arming
        tree = tree_of(pieces: [piece("P1", "deferred")],
                       tree: [fields("P1",
                                     trigger: trigger("peer a", "armed"))])

        assert_equal ["armed", "peer a"],
                     tree.trigger_of("P1").values_at(:state, :spec)
        assert_equal FIRED, tree.trigger_of("P1")[:at]
    end

    def test_a_ledger_without_a_trigger_field_has_none
        tree = Tree.new(reading(pieces: [piece("P1")],
                                tree: [{ "id" => "P1", "parent" => nil,
                                         "next_step" => nil,
                                         "return_point" => nil }]))

        assert_nil tree.trigger_of("P1")
    end
end

# The same through the whole app, on the triggers fixture's ledger.
class ThreadsTriggersPageTest < ViewerTest
    include ThreadsPageSupport

    def threads_fixture = ThreadsTriggersFixture

    def test_the_page_data_carries_the_fired_trigger_of_the_parked_piece
        nodes = document["nodes"].to_h { [it["id"], it] }
        trigger = nodes["P13"]["trigger"]

        assert_equal ["state P1 verified", "fired"],
                     trigger.values_at("spec", "state")
        assert_kind_of Integer, trigger["at"]
        others = nodes.values_at("P3", "P1")
        assert_equal([nil, nil], others.map { it["trigger"] })
    end

    def test_the_page_draws_nothing_itself_of_the_clock
        first = document

        assert_equal first, document
    end
end
