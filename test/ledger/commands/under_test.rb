# frozen_string_literal: true

require_relative "under_case"

# `under` and `new --under`: a parent made, changed and taken off, related
# links made and removed, one event that undo takes back.
class UnderTest < UnderCase
    def test_a_parent_by_address_is_set_and_told
        out = ok("under", BETA, GAMMA)

        assert_includes out, "under: L#{@gamma} #{GAMMA}\n"
        assert_equal [["parent", @gamma, nil]], relations
        assert_equal "under", last_event[:command]
    end

    def test_a_parent_by_id_and_a_goal_of_it
        out = ok("under", BETA, "L#{@gamma}:G1")

        assert_includes out, "under: L#{@gamma} #{GAMMA} G1 \"Build the thing\""
        assert_equal [["parent", @gamma, goal_row(@gamma, 1)]], relations
    end

    def test_a_parent_by_address_and_a_goal_of_it
        ok("under", BETA, "#{GAMMA}:G1")

        assert_equal [["parent", @gamma, goal_row(@gamma, 1)]], relations
    end

    def test_the_parent_is_changed_and_taken_off
        ok("under", BETA, GAMMA)
        ok("under", BETA, DELTA)

        assert_equal [["parent", @delta, nil]], relations
        assert_includes ok("under", BETA, "none"), "not under or related"
        assert_empty relations
    end

    def test_related_links_are_made_and_removed
        out = ok("under", BETA, "--related", GAMMA, "--related", "L#{@delta}")

        assert_includes out, "related: L#{@gamma} #{GAMMA}, L#{@delta}"
        assert_equal [["related", @gamma, nil], ["related", @delta, nil]],
                     relations
        ok("under", BETA, "--unrelated", GAMMA)
        assert_equal [["related", @delta, nil]], relations
    end

    def test_a_link_is_read_from_both_ends
        ok("under", BETA, "--related", GAMMA)

        assert_equal [@beta], related_ids(@gamma)
        assert_equal [@gamma], related_ids(@beta)
    end

    def test_a_link_set_from_the_other_end_is_removed_there
        ok("under", GAMMA, "--related", BETA)

        assert_refused("under", BETA, "--unrelated", GAMMA,
                       "set the link: run `under #{GAMMA} --unrelated " \
                       "L#{@beta}` there")
        ok("under", GAMMA, "--unrelated", BETA)
        assert_empty relations(@gamma)
    end

    def test_an_undo_takes_the_event_back
        ok("under", BETA, GAMMA, "--related", DELTA)
        ok("undo", BETA)

        assert_empty relations
    end

    def test_a_dry_run_writes_nothing
        before = state
        ok("under", BETA, GAMMA, "--dry-run")

        assert_equal before, state
    end

    def test_new_under_makes_the_ledger_a_subproject
        epsilon = "/work/epsilon/LEDGER.md"
        ok("new", epsilon, *GOAL, "--under", "#{GAMMA}:G1")
        id = db[:ledgers].where(place: "/work/epsilon").get(:id)

        assert_equal [["parent", @gamma, goal_row(@gamma, 1)]], relations(id)
        assert_includes ok("show", epsilon), "under: L#{@gamma} #{GAMMA} G1"
    end

    private

    def related_ids(id)
        view = Ledger::Relations.read(db, Ledger::Snapshot.read(db, id))
        view.related.map(&:id)
    end
end
