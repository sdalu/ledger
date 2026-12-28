# frozen_string_literal: true

require "test_helper"
require_relative "support/thread_readings"

# The state word of every item of a tree, by id: one entry per node,
# each the word its node's state is.
class StateWordsTest < Minitest::Test
    include ThreadReadings

    Words = LedgerViewer::Render::StateWords

    def tree = tree_of(pieces: [piece("P1", "verified"), piece("P2")])

    def test_every_node_has_its_state_word
        words = Words.of(tree)

        assert_equal tree.nodes.map(&:id), words.keys
        tree.nodes.each { assert_equal it.state.to_s, words.fetch(it.id) }
    end

    def test_the_words_tell_states_apart
        words = Words.of(tree)

        refute_equal words.fetch("P1"), words.fetch("P2")
    end
end
