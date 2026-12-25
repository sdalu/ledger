# frozen_string_literal: true

require "json"
require "stringio"

require_relative "helper"

# `match`: a message that looks like a thread of another place, named only
# when it beats the best match at the asking place; nothing written to a
# ledger.
class MatchTest < CommandCase
    OTHER = "/work/gamma/LEDGER.md"
    THIRD = "/work/delta/LEDGER.md"
    ROUTE = "sonnet, effort: medium"
    LINE = "this looks like gamma's thread P1 (Repair the viewer restart " \
           "handling)\n"

    def setup
        super
        add(BETA, "Parse the ledger markdown")
        make(OTHER, "Tune the waker", "Repair the viewer restart handling")
    end

    def make(path, goal, piece)
        ok("new", path, "--goal", "#{goal} for good", "--title", goal,
           "--short", goal, "--date", "2026-11-20")
        add(path, piece)
    end

    def add(path, title)
        ok("piece", path, "new", "--title", title, "--route", ROUTE)
    end

    def outcomes = db[:outcomes].where(rule: "threads.wrong-session-matched")

    def test_a_message_matching_another_place_names_its_thread
        assert_equal LINE, ok("match", BETA, "the viewer restart is broken")
        row = outcomes.first
        assert_equal ["threads", "P1", @beta],
                     row.values_at(:kind, :ref, :ledger_id)
        refute_includes row[:detail], "broken"
    end

    def test_a_message_matching_here_prints_nothing
        assert_equal "", ok("match", BETA, "parse the ledger markdown now")
        assert_equal 0, outcomes.count
    end

    def test_a_tie_with_here_prints_nothing_and_one_word_more_names_it
        add(BETA, "Viewer restart parser")
        assert_equal "", ok("match", BETA, "viewer restart")
        assert_equal LINE, ok("match", BETA, "viewer restart handling")
        assert_equal 1, outcomes.count
    end

    def test_a_weak_match_prints_nothing
        assert_equal "", ok("match", BETA, "the viewer looks odd")
        assert_equal 0, outcomes.count
    end

    def test_stop_words_and_short_words_do_not_count
        assert_equal "", ok("match", BETA, "the for and les des une to of")
    end

    def test_french_text_and_accents_match
        make(THIRD, "Gérer les échéances", "Réparer l'écran déjà ouvert")
        out = ok("match", BETA, "Réparer écran ouvert")
        assert_equal "this looks like delta's thread P1 " \
                     "(Réparer l'écran déjà ouvert)\n", out
    end

    def test_a_tie_between_two_other_places_names_neither
        make(THIRD, "Tune timers", "Repair the viewer restart handling")
        assert_equal "", ok("match", BETA, "viewer restart handling")
        assert_equal 0, outcomes.count
    end

    def test_an_empty_text_prints_nothing
        assert_equal "", ok("match", BETA, "")
        assert_equal "", ok("match", BETA, "   ")
    end

    def test_the_text_may_come_from_standard_input
        kept = $stdin
        $stdin = StringIO.new("the viewer restart is broken\n")
        assert_equal LINE, ok("match", BETA)
    ensure
        $stdin = kept
    end

    def test_a_settled_piece_is_not_a_thread
        ok("piece", OTHER, "P1", "--status", "dropped")
        assert_equal "", ok("match", BETA, "the viewer restart is broken")
    end

    def test_json_carries_the_match_or_null
        doc = JSON.parse(ok("match", BETA, "viewer restart", "--json"))
        assert_equal [1, "match", BETA], doc.values_at("schema", "kind", "path")
        assert_equal ["P1", 2, 0, %w[restart viewer]],
                     doc["match"].values_at("code", "score", "here", "shared")
        none = JSON.parse(ok("match", BETA, "nothing alike", "--json"))
        assert_nil none["match"]
    end

    def test_it_writes_no_ledger_and_counts_no_beat
        before = [db[:events].select_map(:id),
                  db[:ledgers].select_map(%i[id beat_line beat_count])]
        ok("match", BETA, "viewer restart")
        assert_equal before, [db[:events].select_map(:id),
                              db[:ledgers].select_map(%i[id beat_line
                                                         beat_count])]
    end

    def test_a_path_with_no_live_ledger_is_refused
        assert_refused("match", "/work/none/LEDGER.md", "viewer restart",
                       "no live ledger")
    end
end
