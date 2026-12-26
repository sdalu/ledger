# frozen_string_literal: true

require "test_helper"
require_relative "support/index_fixture"

# The queue of what waits on the user: grouped by ledger, three each with
# "+k more", the ledger that moved last first; held questions apart.
class IndexQueueTest < ViewerTest
    include IndexFixture

    def setup
        super
        @journal.transaction { at(5) { world } }
        @journal.transaction { at(3) { extras } }
        @html = page
        @queue = @html[%r{<ul class="ix-queue".*?</ul>\n</section>}m] ||
                 @html[%r{<ul class="ix-queue".*</aside>}m]
    end

    def extras
        %w[One Two Three Four Five].each do |name|
            ledger("ask", @thesis, *question("Extra #{name}"))
        end
    end

    def groups = @queue.split('<li class="q-group"').drop(1)

    def test_the_queue_is_grouped_by_ledger
        assert_equal 2, groups.length
        assert_includes groups.first, %(href="/l/#{lid(@thesis)}")
    end

    def test_three_entries_show_and_the_rest_are_behind_more
        shown = groups.first.scan(/<li class="q-item"[^>]*>/)

        assert_equal 6, shown.length
        assert_equal 3, shown.reject { it.include?("hidden") }.length
        assert_includes groups.first, "+3 more"
    end

    def test_a_ledger_that_moved_last_comes_first
        ledger("ask", @figures, *question("Latest"))
        queue = page[%r{<ul class="ix-queue".*</aside>}m]

        assert_operator queue.index(lid(@figures)), :<,
                        queue.index(lid(@thesis))
    end

    def test_every_entry_links_to_its_item
        link = %r{class="q-link pk" href="/l/#{lid(@thesis)}#outline/O\d+"}

        assert_match link, groups.first
    end

    def test_a_held_question_is_not_counted_and_is_listed_apart
        @journal.transaction do
            ledger("ask", @figures, *question("Held one"), "--by", "P1")
        end
        html = page

        assert_includes html, "◆ 7 waiting on you"
        refute_includes html[%r{<ul class="ix-queue".*</aside>}m], "Held one"
        assert_includes html[%r{id="theirs".*?</section>}m], "Held one"
        assert_includes html, "being prepared by P1"
    end
end
