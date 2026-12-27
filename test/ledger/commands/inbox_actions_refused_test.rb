# frozen_string_literal: true

require_relative "helper"

# `Ledger::Inbox.append` of a tree action that is not well formed: refused
# with its reason, nothing filed.
class InboxActionsRefusedTest < CommandCase
    def refused(why, **entry)
        error = assert_raises(Ledger::Refused) do
            Ledger::Inbox.append(@journal, BETA, [{ "text" => "", **entry }],
                                 actor: "viewer:anna")
        end
        assert_includes error.message, why
        assert_equal 0, db[:inbox_entries].count
    end

    def test_an_unknown_action_or_a_wrong_item_is_refused
        refused("action is re-parent", action: "move", item: "P1")
        refused("item is G<n>, P<n>, O<n>, Z<n>", action: "re-parent",
                                                  item: "U1", parent: "P1")
        refused("item goes with its action", item: "P1")
    end

    def test_a_missing_or_wrong_field_is_refused
        refused("parent is missing", action: "re-parent", item: "P1")
        refused("trigger is missing or wrong", action: "park", item: "P1",
                                               trigger: "when you say push")
        refused("into is missing", action: "merge", item: "P1")
        refused("by is missing", action: "supersede", item: "U1")
        refused("into is not a field of re-parent", action: "re-parent",
                                                    item: "P1", parent: "P2",
                                                    into: "P3")
    end

    def test_a_text_that_does_not_fit_is_refused
        refused("needs why it is no thread", action: "not-a-thread",
                                             item: "P1")
        refused("is one line", action: "open-here", item: "P1",
                               text: "two\nlines")
        refused("no text", action: "done-and-back", item: "P1",
                           text: "words")
    end

    def test_a_keep_needs_its_reason_and_an_open_takes_a_one_line_note
        refused("needs why it is kept", action: "keep", item: "Z1")
        refused("the note on the line is one line", action: "open",
                                                    item: "Z1",
                                                    text: "two\nlines")
        refused("item is Z<n>", action: "keep", item: "P1", text: "why")
        refused("item is Z<n>", action: "open", item: "U1")
    end

    def test_an_acted_on_is_an_ask_alone_with_no_words
        refused("item is U<n>", action: "acted-on", item: "P1")
        refused("no text", action: "acted-on", item: "U1", text: "done")
    end
end
