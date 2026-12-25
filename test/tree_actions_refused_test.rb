# frozen_string_literal: true

require "test_helper"
require_relative "support/tree_actions"

# What the tree actions sent to /say are refused for, each a 409 that
# writes nothing: an item this ledger does not hold (another ledger's too),
# a thread done, dropped or given up, a loop, a field missing or wrong.
class TreeActionsRefusedTest < ViewerTest
    include TreeActions

    # [why, action, item, fields]: each must answer 409 with `why`.
    GONE = [
        ["P6 is verified", "park", "P6", { trigger: "commit" }],
        ["P7 is dropped", "merge", "P7", { into: "P1" }],
        ["P10 is kept", "re-parent", "P10", { parent: "P13" }],
        ["G1 is done", "open-here", "G1", { text: "a thread" }],
        ["The target O2 is answered", "merge", "O1", { into: "O2" }],
        ["The parent P7 is dropped", "re-parent", "P1", { parent: "P7" }],
        ["U5 is superseded", "supersede", "U5", { by: "U6" }]
    ].freeze
    UNKNOWN = [
        ["No such item", "re-parent", "P99", { parent: "P13" }],
        ["No such item", "supersede", "U99", { by: "U6" }],
        ["is no thread of this ledger", "re-parent", "P1", { parent: "P99" }],
        ["is no thread of this ledger", "merge", "P1", { into: "P99" }],
        ["is no ask of this ledger", "supersede", "U4", { by: "U99" }]
    ].freeze
    LOOPS = [
        ["cannot sit under itself", "re-parent", "P13", { parent: "P15" }],
        ["cannot sit under itself", "re-parent", "P14", { parent: "P14" }],
        ["cannot sit under itself", "merge", "P13", { into: "P15" }]
    ].freeze
    MISSING = [
        ["needs its parent", "re-parent", "P1", {}],
        ["needs its trigger", "park", "P1", {}],
        ["needs its into", "merge", "P1", {}],
        ["needs its by", "supersede", "U4", {}],
        ["needs why it is no thread", "not-a-thread", "P9", {}],
        ["needs the title of the new thread", "open-here", "P13", {}],
        ["Name the item", "merge", "", { into: "P9" }],
        ["An action is", "move", "P1", {}]
    ].freeze
    WRONG = [
        ["trigger is missing or wrong", "park", "P1",
         { trigger: "when you say push" }],
        ["not of one kind", "merge", "P1", { into: "O1" }],
        ["cannot be merged into itself", "merge", "P1", { into: "P1" }],
        ["nothing to go back to", "done-and-back", "P1", {}],
        ["is not an item this action takes", "merge", "U1", { into: "P1" }],
        ["only a piece still planned", "not-a-thread", "P2", {}],
        ["is one line", "open-here", "P13", { text: "two\nlines" }],
        ["has no text", "merge", "P1", { into: "P9", text: "why" }],
        ["cannot be superseded by itself", "supersede", "U4", { by: "U4" }]
    ].freeze

    # Each of CASES refused with its reason, and nothing written.
    def assert_all_refused(cases)
        cases.each do |why, action, item, fields|
            before = [items, counts]
            act(action, item, **fields)

            assert_equal 409, last_response.status, "#{action} #{item}"
            assert_includes last_response.body, why
            assert_equal before, [items, counts], "#{action} #{item} wrote"
        end
    end

    def test_an_unknown_item_is_refused = assert_all_refused(UNKNOWN)

    def test_a_thread_done_or_dropped_is_refused = assert_all_refused(GONE)

    def test_a_parent_loop_is_refused = assert_all_refused(LOOPS)

    def test_a_missing_field_is_refused = assert_all_refused(MISSING)

    def test_a_wrong_field_is_refused = assert_all_refused(WRONG)

    def test_an_item_of_another_ledger_is_refused
        other = File.join(@dir, "other", ".claude", "LEDGER.md")
        ThreadsFixture.build(@journal, other)
        lid = Digest::SHA1.hexdigest(other)[0, 10]
        # P15 is an item of the parents fixture's ledger only
        before = counts
        body = URI.encode_www_form([["token", token], %w[action re-parent],
                                    %w[item P15], %w[parent G1]])
        https("/l/#{lid}/say", :post, body, form)

        assert_equal 409, last_response.status
        assert_equal before, counts
    end
end
