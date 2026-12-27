# frozen_string_literal: true

require "test_helper"
require_relative "support/staged_card"

# A summary diff: the commit scope text once under the head, the files
# grouped by directory and ordered by their changed lines, a note on a row
# only where one part of the scope names that file alone.
class CommitDiffListTest < ViewerTest
    include StagedCard

    SCOPE_AT = PIECE.index("--scope") + 1

    # The card of a second piece, awaiting its commit word under SCOPE.
    def scoped(scope)
        args = PIECE.dup
        args[SCOPE_AT] = scope
        args[args.index("Fix the reorder")] = "Scoped"
        ledger("piece", *args)
        ledger("piece", "P2", "--diff")
        sign_in
        https "/l/#{@lid}/pane/P2"
        last_response.body[%r{<section[^>]*data-section="change".*?</section>}m]
    end

    def stage_all(**files)
        files.each do |name, lines|
            path = name.to_s.tr("+", "/")
            FileUtils.mkdir_p(File.dirname(File.join(@repo, path)))
            stage(path, "x\n" * lines)
        end
    end

    def row(html, name)
        shown = %(<code class="diff-name">#{Regexp.escape(name)}</code>)
        html[%r{<summary>#{shown}.*?</summary>}m]
    end

    def test_a_bare_path_list_is_shown_once_at_the_head_and_on_no_row
        stage_all("a.txt": 70, "d+b.txt": 3, "d+c.txt": 2)
        html = scoped("commit = a.txt, d/b.txt, d/c.txt")

        assert_equal 1, html.scan("commit = a.txt, d/b.txt, d/c.txt").size
        assert_includes html, '<details class="diff-scope"><summary>'
        refute_includes html, "diff-what"
    end

    def test_a_part_naming_one_exact_path_is_a_note_on_that_row_only
        stage_all("a.txt": 70, "d+b.txt": 3, "d+c.txt": 2)
        html = scoped("commit = a.txt, d/b.txt; d/c.txt gets the new header")

        assert_equal 1, html.scan("diff-what").size
        assert_includes row(html, "c.txt"), "d/c.txt gets the new header"
        refute_includes row(html, "a.txt"), "diff-what"
        refute_includes row(html, "b.txt"), "diff-what"
    end

    def test_a_part_naming_two_staged_paths_is_no_note
        stage_all("a.txt": 70, "b.txt": 3)
        html = scoped("commit = a.txt; a.txt and b.txt change together")

        assert_equal 1, html.scan("diff-what").size
        assert_includes row(html, "a.txt"), '<span class="diff-what">a.txt<'
        refute_includes row(html, "b.txt"), "diff-what"
    end

    def test_a_path_is_not_matched_inside_a_longer_path
        stage_all("README.md": 70, "hw+x+README.md": 3)
        html = scoped("commit = the files; the hw/x/README.md overview")

        refute_includes row(html, "README.md"), "diff-what"
        assert_includes row(html, "hw/x/README.md"),
                        "the hw/x/README.md overview"
    end

    def test_a_directory_of_several_files_heads_them_and_a_lone_file_is_whole
        stage_all("d+a.txt": 3, "d+b.txt": 50, "e+c.txt": 20, "top.txt": 30)
        html = scoped("commit = all")

        assert_includes html, '<p class="diff-dir"><code>d/</code></p>'
        assert_includes html, '<code class="diff-name">e/c.txt</code>'
        refute_includes html, '<code class="diff-name">d/b.txt</code>'
        assert_includes html, '<code class="diff-name">b.txt</code>'
    end

    def test_groups_and_files_are_ordered_largest_first
        stage_all("d+a.txt": 3, "d+b.txt": 50, "e+c.txt": 20, "top.txt": 30)
        names = scoped("commit = all").scan(/diff-name">([^<]+)</)

        assert_equal %w[b.txt a.txt top.txt e/c.txt], names.flatten
    end

    def test_a_group_is_named_by_the_directory_its_files_share
        stage_all("d+x+a.txt": 40, "d+x+y+b.txt": 40)
        html = scoped("commit = all")

        assert_includes html, "<code>d/x/</code>"
        assert_includes html, '<code class="diff-name">y/b.txt</code>'
    end

    def test_a_piece_without_scope_draws_no_scope_block
        text = "diff --git a/a.txt b/a.txt\n@@ -0,0 +1,70 @@\n#{"+x\n" * 70}"
        diff = { "tree" => "t", "text" => text, "size" => text.bytesize,
                 "at" => "2026-11-30T18:04:00Z" }
        piece = { "id" => "P1", "awaits" => [{ "word" => "commit" }],
                  "scope" => [], "diff" => diff }
        html = LedgerViewer::Render::CommitDiff.new(nil).html(piece)

        assert_includes html, '<ul class="diff-files">'
        refute_includes html, "diff-scope"
    end
end
