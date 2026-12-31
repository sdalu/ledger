# frozen_string_literal: true

require "json"

require "test_helper"
require_relative "support/index_fixture"

# What the rail is drawn from (public/rail.js): the index's model, which
# GET /model answers and both pages embed, with the tree, the order of the
# squares, of the queue and of Resume the rail needs beyond the nodes. The
# server draws none of it.
class RailModelTest < ViewerTest
    include IndexFixture

    EMBED = Regexp.new('<script type="application/json" data-rail-data' \
                       "[^>]*>(.*?)</script>", Regexp::MULTILINE)

    def setup
        super
        @journal.transaction { world }
    end

    def test_the_index_embeds_the_model_the_route_answers
        html = page
        https "/model"

        assert_equal last_response.body, html[EMBED, 1]
    end

    def test_a_ledger_page_embeds_the_same_model
        html = page
        https "/l/#{lid(@figures)}"

        assert_equal html[EMBED, 1], last_response.body[EMBED, 1]
    end

    def test_the_embedded_model_holds_no_markup_a_script_would_end_on
        refute_includes page[EMBED, 1], "<"
    end

    def test_the_server_draws_no_rail_of_its_own
        sign_in
        https "/l/#{lid(@figures)}"
        html = last_response.body

        assert_includes html, %(<ul class="rail-minis" data-rail-slot="minis">)
        assert_includes html, %(<div class="rail-full" data-rail-slot="full">)
        refute_includes html, "rq-group"
    end

    def test_the_tree_puts_a_subproject_under_its_ledger
        root = rail["tree"].find { it["lid"] == lid(@thesis) }

        assert_equal [{ "lid" => lid(@figures), "subs" => [] }], root["subs"]
    end

    def test_ledgers_of_one_place_with_no_relation_are_one_family
        other = make(address("thesis", "other"), GOALS.first, beside: true)
        family = rail["tree"].find { it.key?("family") }

        assert_equal "thesis", family["family"]
        assert_equal [lid(@thesis), lid(other)].sort, lids(family["branches"])
    end

    def test_the_squares_are_the_newest_write_first
        nodes = model["ledgers"].sort_by { -it["updated"] }

        assert_equal lids(nodes, sorted: false), rail["minis"]
    end

    def test_the_queue_lists_the_ledgers_owed_something
        owed = model["ledgers"].select { it["figures"]["waiting"].positive? }

        assert_equal lids(owed), rail["queue"].sort
        refute_empty rail["queue"]
    end

    def test_resume_names_a_project_and_the_ledger_of_its_last_item
        resume = rail["resume"]

        assert_equal [lid(@figures)], lids(resume, sorted: false)
        assert_equal "thesis", resume.first["name"]
        assert_equal "P1", node_of(@figures)["pin"]["id"]
    end

    def test_a_node_says_what_waits_in_its_ledger_as_entries
        waits = node_of(@figures)["waits"]

        assert_equal %w[held owed sent], waits.keys.sort
        assert_equal %w[attach id moved since tag title view],
                     waits["owed"].first.keys.sort
    end

    private

    def model
        @model ||= begin
            sign_in
            https "/model"
            JSON.parse(last_response.body)
        end
    end

    def rail = model["rail"]

    def node_of(address) = model["ledgers"].find { it["lid"] == lid(address) }

    # The lids of ROWS (nodes, or what names a ledger), sorted unless not.
    def lids(rows, sorted: true)
        found = rows.map { |row| row["lid"] }
        sorted ? found.sort : found
    end
end
