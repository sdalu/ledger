# frozen_string_literal: true

require "json"

require "test_helper"
require_relative "support/ledger_fixture"
require_relative "support/sends"

# One word for several pieces, moved from the cards page to the band's
# Waiting on you panel: the page's data (band.groups) names each set of two
# or more pieces awaiting the same words with what Send all would do, and
# the send is the one request it always was (POST say-all).
class BandGroupsTest < ViewerTest
    include LedgerFixture
    include Sends

    DATA = %r{<script type="application/json" data-threads-data>(.*?)</script>}m
    PIECE = ["--route", "sonnet, effort: low", "--problem", "p",
             "--risk", "6/10 — some", "--plan", "go", "--no-picture",
             "a rename", "--status", "verified", "--verified-by", "me",
             "--evidence", "ok"].freeze

    def build_fixture
        super
        %w[commit commit deploy].each_with_index do |word, at|
            ledger("piece", "new", *PIECE, "--title", "piece #{at + 1}")
            ledger("piece", "P#{at + 1}", "--awaits", word)
        end
    end

    def groups
        sign_in
        https "/l/#{@lid}"
        JSON.parse(last_response.body[DATA, 1]).dig("band", "groups")
    end

    def test_two_pieces_awaiting_the_same_word_make_one_group
        found = groups

        assert_equal 1, found.length
        assert_equal %w[P1 P2], found.first["refs"]
        assert_equal %w[commit], found.first["words"]
        assert_equal ["Commit"], found.first["labels"].map(&:capitalize)
    end

    def test_a_group_says_what_sending_all_does
        summary = groups.first["summary"]

        assert_equal 2, summary["count"]
        assert_equal 2, summary["words"]
        assert_equal [], summary["irreversible"]
    end

    def test_a_lone_piece_makes_no_group
        assert_equal([%w[P1 P2]], groups.map { it["refs"] })
    end

    def test_a_group_is_gone_once_its_words_are_sent
        sign_in
        say([%w[ref P1], %w[word commit]])

        assert_empty groups
    end

    def test_the_send_files_one_word_entry_per_piece
        sign_in
        say([["refs", "P1 P2"], %w[word commit]], route: "say-all")

        assert_equal 303, last_response.status
        assert_equal([%w[P1 commit], %w[P2 commit]],
                     entries.map { it.values_at("ref", "word") })
    end

    def test_a_piece_that_awaits_other_words_refuses_it_all
        sign_in
        say([["refs", "P1 P3"], %w[word commit]], route: "say-all")

        assert_equal 409, last_response.status
        assert_empty entries
    end

    def test_the_page_loads_the_script_of_the_groups
        sign_in
        https "/l/#{@lid}"

        body = assembled(last_response.body)

        assert_includes body, "data-group-send"
        assert_includes body, "-all'"
    end
end
