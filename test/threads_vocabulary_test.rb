# frozen_string_literal: true

require "test_helper"
require_relative "support/asks_fixture"
require_relative "support/threads_page"

# One vocabulary on every surface of the ledger's page: the six state
# words and one legend; kept a reason, not a state (done with evidence,
# live and flagged without); the asks and the noticed lines with their
# codes, in the record as in the tree.
class ThreadsVocabularyTest < ViewerTest
    include ThreadsPageSupport

    STATES = %w[unopened live waiting parked done dropped].freeze
    SCOPE = %r{<details class="done-fold" id="\S+-scope">.*?</details>}m
    CHIP = %r{<span class="thr-chip is-(\w+)">\w+</span>}

    def setup
        super
        AsksFixture.build(@journal, @ledger)
    end

    def node(title) = document["nodes"].find { it["title"] == title }

    def record
        @signed ||= sign_in
        https "/l/#{@lid}/record"
        last_response.body
    end

    # The list item of `html` that holds `words`.
    def row(html, words)
        html[%r{<li[^>]*>(?:(?!</li>).)*#{Regexp.escape(words)}.*?</li>}m]
    end

    def pane(id)
        @signed ||= sign_in
        https "/l/#{@lid}/pane/#{id}"
        last_response.body
    end

    def test_a_kept_piece_with_evidence_is_done_and_says_why
        kept = node("kept, with its evidence")

        assert_equal "done", kept["state"]
        assert_equal "kept: the user holds it too", kept["reason"]
        refute(kept["flags"].any? { it["rule"] == "kept-no-evidence" })
    end

    def test_a_kept_piece_without_evidence_is_live_and_flagged
        kept = node("kept, still going")

        assert_equal "live", kept["state"]
        assert_equal "kept: runs by itself", kept["reason"]
        rules = kept["flags"].map { it["rule"] }

        assert_equal ["kept-no-evidence"], rules
    end

    def test_a_kept_piece_awaiting_a_word_is_waiting_and_not_flagged
        kept = node("kept, awaiting you")

        assert_equal "waiting", kept["state"]
        assert_empty kept["flags"]
    end

    def test_no_node_carries_a_word_outside_the_six_states
        words = document["nodes"].map { it["state"] }.uniq

        assert_empty words - STATES
        assert_equal STATES, STATES & words, "the fixture shows every state"
    end

    def test_there_is_one_legend_before_the_views_with_the_six_words_in_order
        html = page
        legend = html[%r{<ul class="thr-legend".*?</ul>}m]

        assert_equal 1, html.scan('class="thr-legend"').length
        assert_equal STATES, legend.scan(CHIP).flatten
        assert_operator html.index('class="thr-legend"'), :<,
                        html.index('<section class="thr-view"')
        assert_equal 6, html.scan('<section class="thr-view"').length
    end

    def test_the_legend_defines_each_word_and_says_what_kept_is
        defs = page[%r{<details class="thr-defs">.*?</details>}m]

        STATES.each { assert_includes defs, ">#{it}</span></dt>" }
        assert_includes defs, "kept is a reason, not a state"
        assert_includes defs, "an ask waits only as an answer unread"
    end

    def test_the_record_lists_pieces_in_the_states_words
        html = record

        assert_includes html, "Pieces done, dropped or kept"
        refute_includes html, "verified, kept or dropped"
        done = row(html, "kept, with its evidence")
        live = row(html, "kept, still going")

        assert_includes done, ">done</span>"
        assert_includes done, "kept: the user holds it too"
        assert_includes live, ">live</span>"
        assert_includes live, "kept: runs by itself"
    end

    def test_the_record_lists_the_noticed_lines_with_their_codes
        html = record
        scope = html[SCOPE]

        assert_includes scope, '<span class="l">Z</span>'
        assert_includes scope, '<span class="n">1</span>'
        assert_includes scope, ">unopened</span>"
        assert_includes scope, "the old header wraps at 300 px"
    end

    def test_a_noticed_lines_pane_offers_what_the_tool_takes_today
        html = pane("Z1")

        assert_includes html, 'data-tree="not-a-thread"'
        assert_includes html, 'data-tree="re-parent"'
        later = html.scan(/<button[^>]*data-note-action="(open|keep)"[^>]*>/)

        assert_equal 2, later.length
        assert_includes html, "comes with P37"
    end

    def test_a_piece_pane_has_no_noticed_line_section
        refute_includes pane("P1"), 'data-section="noticed"'
    end

    def test_an_asks_pane_says_the_states_word_and_why
        html = pane("U1")

        assert_includes html, '<span class="thr-chip is-waiting">waiting</span>'
        assert_includes html, "answer unread"
    end
end
