# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"

# The record folds draw the pictures beside their items: a settled
# piece's before and after under Pieces verified, kept or dropped, and
# the picture of the option a decision on a question chose under
# Decisions, on the live page and on the closed ledger's read-only page.
class RecordPicturesTest < ViewerTest
    include LedgerFixture

    ASK = ["which look?", "--title", "Which look", "--problem", "two looks",
           "--risk", "2/10 — a restyle", "--choices",
           "A = flat; slow | B = deep; slow",
           "--recommend", "A, it is simpler",
           "--no-picture", "each option carries its own"].freeze
    PIECE = ["new", "--title", "Restyle the card", "--route",
             "sonnet, effort: low", "--status", "verified",
             "--verified-by", "me", "--evidence", "suite green"].freeze

    # O1 answered for A, whose option has a picture; P1 verified with
    # its before and after.
    def build_fixture
        ledger("new", *GOAL)
        ledger("ask", *ASK)
        files = { "flat.svg" => "<svg/>", "deep.svg" => "<svg/>",
                  "before.svg" => "<svg/>", "after.svg" => "<svg/>" }
        files.each { |name, body| File.write(File.join(@dir, name), body) }
        choice("flat", "A")
        choice("deep", "B")
        ledger("piece", *PIECE)
        %w[before after].each { side(it) }
        ledger("answer", "O1", "--decision", "\"A = flat\" — simpler")
    end

    def choice(name, label)
        ledger("mockup", File.join(@dir, "#{name}.svg"), "--question", "O1",
               "--choice", label)
    end

    def side(role)
        ledger("mockup", File.join(@dir, "#{role}.svg"), "--piece", "P1",
               "--#{role}")
    end

    def live
        sign_in
        https "/l/#{@lid}/cards"
        last_response.body
    end

    def closed
        ledger("close", "--abandon")
        sign_in
        shut = @journal.db[:ledgers].exclude(closed_at: nil).get(:id)
        https "/closed/L#{shut}"
        last_response.body
    end

    # The fold KEY of the record: its markup up to the next fold.
    def fold(body, key)
        from = body.index(%(-#{key}"><summary>)) or flunk("no #{key} fold")
        body[from..].split(%(<details class="done-fold"), 2).first
    end

    def test_a_verified_piece_shows_its_pair_in_the_record_on_the_live_page
        settled = fold(live, "pieces-settled")

        assert_includes settled, %(<figure class="mock-tile is-pair">)
        assert_equal %w[Before After],
                     settled.scan(%r{<span class="side-name">(\w+)</span>})
                            .flatten
    end

    def test_a_decision_shows_the_picture_of_the_option_it_chose
        decisions = fold(live, "decisions")

        assert_includes decisions, "/flat.svg"
        refute_includes decisions, "/deep.svg"
        assert_includes decisions, %(class="a-expand")
    end

    def test_the_closed_page_draws_both_under_a_signed_key
        body = closed
        assert_equal 200, last_response.status, body[0, 300]
        record = body[/<h2 id="record">.*/m]

        assert_includes record, %(<figure class="mock-tile is-pair">)
        assert_match %r{/m/k/[^/]+/L?\w+/flat\.svg}, record
        refute_includes record, "/deep.svg"
        assert_read_only(body)
    end

    def assert_read_only(body)
        shown = body.gsub(%r{<(style|script)>.*?</\1>}m, "")

        assert_equal 0, shown.scan("<form").length
    end
end
