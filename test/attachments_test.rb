# frozen_string_literal: true

require "test_helper"

# The attachments marker's words and glyphs: the name says each kind and
# its count, nothing is drawn for none, and the script that draws the
# marker for the views it draws holds the same glyphs and words as the
# Ruby one.
class AttachmentsTest < Minitest::Test
    A = LedgerViewer::Render::Attachments
    ENTRY = Regexp.new("(\\w+): \\{one: '([^']*)', many: '([^']*)', " \
                       "fold: '(\\w+)', path: '([^']*)'\\}")
    SCRIPT = File.read(File.expand_path("../public/attachments.js", __dir__),
                       encoding: "UTF-8")

    def test_the_name_says_each_kind_and_its_count
        assert_equal "2 pictures, a diff", A.name("picture" => 2, "diff" => 1)
        assert_equal "a page, 3 figures", A.name("page" => 1, "figure" => 3)
    end

    def test_the_name_is_empty_for_none_and_zero
        assert_equal "", A.name({})
        assert_equal "", A.name("picture" => 0, "diff" => 0)
    end

    def test_no_marker_is_drawn_for_none
        assert_equal "", A.marker({}, "P1")
        assert_equal "", A.marker({ "diff" => 0 }, "P1")
    end

    def test_the_marker_carries_its_name_its_item_and_the_fold_of_each_kind
        html = A.marker({ "picture" => 2, "diff" => 1 }, "P1")

        assert_includes html, %(aria-label="2 pictures, a diff")
        assert_includes html, %(data-att="P1")
        assert_equal %w[pics pics diff],
                     html.scan(/data-att-fold="(\w+)"/).flatten
        assert_equal %w[2 1], html.scan(%r{</svg>(\d+)</span>}).flatten
    end

    def test_a_marker_on_a_page_of_several_ledgers_names_its_ledger
        html = A.marker({ "page" => 1 }, "O1", lid: "abc")

        assert_includes html, %(data-att="O1" data-att-lid="abc")
    end

    def test_the_script_holds_the_glyphs_and_words_of_the_ruby_helper
        table = SCRIPT[/const ATT = \{(.*?)\n  \};/m, 1]
        kinds = A::KINDS.map do |kind, spec|
            [kind, spec.one, spec.many, spec.fold, spec.path]
        end

        assert_equal kinds, table.scan(ENTRY)
    end

    def test_no_other_script_keeps_a_table_of_its_own
        others = %w[threads.js rail.js].map do |name|
            File.read(File.expand_path("../public/#{name}", __dir__),
                      encoding: "UTF-8")
        end

        others.each { refute_match(/many: '/, it) }
    end
end
