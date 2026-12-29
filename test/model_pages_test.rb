# frozen_string_literal: true

require "json"

require "test_helper"
require_relative "support/ledger_fixture"
require_relative "support/threads_page"

# The models the pages' scripts follow a change by: GET /l/ID/model, the
# very JSON the ledger's page embeds, and GET /model, the index's, each
# named by its stamp (its ETag) and answered 304 to a request that holds
# it.
class ModelPagesTest < ViewerTest
    include ThreadsPageSupport

    def test_the_ledger_model_is_the_json_the_page_embeds
        embedded = page[ThreadsPageSupport::DATA, 1]
        https "/l/#{@lid}/model"

        assert_equal 200, last_response.status
        assert_equal embedded, last_response.body
        assert_match %r{\Aapplication/json}, last_response.content_type
    end

    def test_the_model_carries_what_the_header_slot_says
        slot = page[%r{data-stamp-slot>(.*?)</p>}m, 1]
        https "/l/#{@lid}/model"

        assert_equal slot, JSON.parse(last_response.body)["written"]
    end

    def test_the_ledger_model_is_named_by_its_ledgers_stamp
        stamp = page[/data-stamp="(\h+)"/, 1]
        https "/l/#{@lid}/model"

        assert_equal %("#{stamp}"), last_response.headers["ETag"]
        assert_equal stamp, JSON.parse(last_response.body)["rev"]
        assert_equal "no-cache", last_response.headers["Cache-Control"]
    end

    def test_a_request_that_holds_the_stamp_is_answered_without_a_body
        tag = model_tag("/l/#{@lid}/model")
        holding("/l/#{@lid}/model", tag)

        assert_equal 304, last_response.status
        assert_empty last_response.body
        assert_equal "no-cache", last_response.headers["Cache-Control"]
    end

    def test_a_write_to_the_ledger_moves_the_model_past_a_held_stamp
        tag = model_tag("/l/#{@lid}/model")
        LedgerCommands.run(@journal, "piece", @ledger, "P1", "--title",
                           "renamed")
        holding("/l/#{@lid}/model", tag)

        assert_equal 200, last_response.status
        refute_equal tag, last_response.headers["ETag"]
        assert_includes last_response.body, "renamed"
    end

    def test_a_write_to_another_ledger_leaves_the_ledger_model_as_it_was
        tag = model_tag("/l/#{@lid}/model")
        another_ledger
        holding("/l/#{@lid}/model", tag)

        assert_equal 304, last_response.status
    end

    def test_a_ledger_that_is_not_live_has_no_model
        sign_in
        https "/l/0123456789/model"

        assert_equal 404, last_response.status
    end

    def test_the_models_are_behind_the_sign_in
        https "/l/#{@lid}/model"
        first = last_response.status
        https "/model"

        assert_equal [401, 401], [first, last_response.status]
    end

    def test_the_index_model_holds_each_live_ledgers_node
        model_tag("/model")
        model = JSON.parse(last_response.body)

        assert_equal live, model["ledgers"].length
        assert_equal %("#{model["rev"]}"), last_response.headers["ETag"]
    end

    def test_the_index_model_says_a_time_in_milliseconds
        model_tag("/model")
        node = node_of(JSON.parse(last_response.body))

        assert_kind_of Integer, node["updated"]
        assert_operator node["updated"], :>, 1_600_000_000_000
    end

    def test_the_index_model_is_held_by_its_stamp_across_all_ledgers
        tag = model_tag("/model")
        held = live
        another_ledger
        holding("/model", tag)

        assert_equal 200, last_response.status
        assert_equal held + 1, JSON.parse(last_response.body)["ledgers"].length
    end

    private

    # The ETag of PATH's model, signed in.
    def model_tag(path)
        sign_in
        https path
        last_response.headers["ETag"]
    end

    # PATH asked again by a request that holds TAG.
    def holding(path, tag)
        https path, :get, nil, "HTTP_IF_NONE_MATCH" => tag
    end

    def another_ledger
        other = File.join(@dir, "other", ".claude", "LEDGER.md")
        LedgerCommands.run(@journal, "new", other, *LedgerFixture::GOAL)
    end

    def live = @journal.db[:ledgers].where(closed_at: nil).count

    def node_of(model) = model["ledgers"].find { it["lid"] == @lid }
end
