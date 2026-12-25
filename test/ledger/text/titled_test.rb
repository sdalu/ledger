# frozen_string_literal: true

require_relative "../helper"
require "ledger/text/titled"

# Text::Titled: which codes of a text stand without their title.
class TitledTest < Minitest::Test
    Titled = Ledger::Text::Titled
    LEDGERS = [["a", 1, { "P1" => "Bench pairs ready", "O2" => "Which viewer",
                          "D1" => "Measured twice" }]].freeze

    def bare(text) = Titled.bare(text, LEDGERS).map(&:code)

    def test_each_kind_of_item_is_read
        assert_equal %w[P1 O2 D1], bare("P1, O2 and D1")
    end

    def test_a_letter_outside_the_kinds_and_a_path_are_not_read
        assert_empty bare("W1, N3, S4, lib/P1 and a/P1.rb")
    end

    def test_one_bare_occurrence_among_titled_ones_holds
        assert_equal %w[P1],
                     bare("P1 (bench pairs ready) is out. Later P1 is back.")
    end

    def test_a_table_row_is_one_sentence
        assert_empty bare("| P1 | bench pairs ready | out |")
    end

    def test_a_tilde_fence_and_a_double_backtick_span_hide_codes
        assert_empty bare("x ``P1`` y\n~~~\nO2\n~~~\n")
    end

    def test_the_title_is_folded_for_case_and_spacing
        assert_empty bare("P1 is BENCH  pairs   ready")
    end
end
