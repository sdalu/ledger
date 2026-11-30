# frozen_string_literal: true

require "json"

require_relative "helper"

# `piece --context TEXT`: plain words on where a piece sits, what is seen
# today and why, stored on the piece, shown right after its title on its
# line, carried by the JSON, cleared by ''. A question's answer that led
# to the piece rides in the JSON as `chosen_in`.
class ContextTest < CommandCase
    ROUTE = ["--route", "sonnet, effort: low"].freeze
    WORDS = "the page loses its place on reload"
    QUESTION = ["which?", "--title", "Which one", "--problem", "two",
                "--risk", "5/10 — meh", "--choices",
                "A = one; slow | B = two; slow", "--recommend", "A, simple",
                "--no-picture", "a choice of words"].freeze

    def setup
        super
        ok("piece", BETA, "new", "--title", "Keep the place", *ROUTE)
    end

    def piece(*) = ok("piece", BETA, "P1", *)

    def stored = db[:pieces].where(n: 1).get(:context)

    def pieces = JSON.parse(ok("show", "--json", BETA))["pieces"]

    def test_a_context_is_stored_and_shown_after_the_title
        out = piece("--context", WORDS, "--what", "scroll offset")

        assert_equal WORDS, stored
        assert_includes out,
                        "Keep the place: scroll offset — context: #{WORDS}"
    end

    def test_a_context_comes_with_a_new_piece
        out = ok("piece", BETA, "new", "--title", "Second", *ROUTE,
                 "--context", "seen on mobile")

        assert_includes out, "— context: seen on mobile"
    end

    def test_an_empty_context_clears_it
        piece("--context", WORDS)
        out = piece("--context", "")

        assert_nil stored
        refute_includes out, "context:"
    end

    def test_a_piece_without_one_shows_none
        refute_includes piece("--what", "x"), "context:"
        assert_nil pieces.first["context"]
    end

    def test_json_carries_it
        piece("--context", WORDS)

        assert_equal WORDS, pieces.first["context"]
    end

    def test_json_names_the_question_that_led_to_the_piece
        ok("ask", BETA, *QUESTION)
        ok("piece", BETA, "new", "--title", "Build it", *ROUTE,
           "--builds", "O1")

        assert_nil pieces.last["chosen_in"]
        ok("answer", BETA, "O1", "--decision", "\"A = one\" — simple")
        chosen = pieces.last["chosen_in"]

        assert_equal ["O1", "Which one"], chosen.values_at("question", "title")
    end
end
