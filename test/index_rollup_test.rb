# frozen_string_literal: true

require "test_helper"
require_relative "support/index_fixture"

# The one roll-up rule: a row's own figures, then "+N waiting in k
# subprojects"; a parent folded over a waiting subproject never says that
# nothing waits.
class IndexRollupTest < ViewerTest
    include IndexFixture

    def setup
        super
        @journal.transaction { world }
    end

    def test_a_parent_says_its_own_figures_then_what_its_subprojects_add
        row = row(page, @thesis)
        head = row.split('<div class="body">').first

        assert_includes head, "◆ 1 waiting"
        assert_includes head, "+1 waiting in 1 subproject"
    end

    def test_a_parent_with_nothing_of_its_own_never_says_nothing_waits
        ledger("answer", @thesis, "O1", "--decision", "\"A = one\" — simple")
        head = row(page, @thesis).split('<div class="body">').first

        refute_includes head, "nothing waits on you"
        refute_includes head, "◆ 1 waiting"
        assert_includes head, "+1 waiting in 1 subproject"
    end

    def test_the_subproject_sits_under_the_goal_it_serves
        goal = row(page, @thesis)[%r{<li class="ix-goal">.*?G1.*?</li>\n</ul>}m]

        assert_includes goal, "subproject of thesis · G1"
        assert_includes goal, "+1 waiting in 1 subproject"
    end

    def test_the_subproject_is_drawn_once
        assert_equal 1, page.scan(%(data-key="n:#{lid(@figures)}")).length
    end

    def test_a_subproject_with_nothing_waiting_says_so_of_itself
        ledger("answer", @figures, "O1", "--decision", "\"A = one\" — simple")
        body = page

        assert_includes row(body, @figures).split('<div class="body">').first,
                        "nothing waits on you"
        refute_includes row(body, @thesis).split('<div class="body">').first,
                        "waiting in 1 subproject"
    end

    def test_ledgers_in_one_place_with_no_relation_are_siblings
        beside = make(address("thesis", "notes"), GOALS.first, beside: true)
        html = page

        assert_includes html, "2 ledgers, no relation drawn"
        assert_includes html, %(data-key="n:#{lid(beside)}")
        assert_match(/class="node family/, html)
    end
end
