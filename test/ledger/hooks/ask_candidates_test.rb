# frozen_string_literal: true

require "minitest/autorun"

$LOAD_PATH.unshift File.expand_path("../../../lib", __dir__)
require "ledger/hooks/ask_candidates"

# AskCandidates: the sentences that may be asks, and what settles them.
class AskCandidatesTest < Minitest::Test
    Candidates = Ledger::Hooks::AskCandidates

    def of(text) = Candidates.of(text)

    def test_questions_and_imperatives_are_candidates
        text = "Fine. Where is the file? Please add a column to the page."

        assert_equal ["Where is the file?", "Please add a column to the page."],
                     of(text)
    end

    def test_french_imperatives_and_questions
        assert_equal ["Ajoute une colonne à la page.", "Où est le fichier ?"],
                     of("Ajoute une colonne à la page.\nOù est le fichier ?")
    end

    def test_statements_short_sentences_and_code_are_not
        text = "The page is fine.\nWhy?\n> Where is it quoted?\n" \
               "```\nrun the thing now?\n```\nAddress book is long."

        assert_empty of(text)
    end

    def test_a_poll_is_no_candidate
        assert_empty of("remains?\nWhat remains?\nstatus?\nETA?")
        assert_equal ["status?", "eta?"], Candidates.polls("status? ok\neta?")
    end

    def test_a_verb_is_a_word_not_a_prefix
        assert_empty of("Addressing the page will be done later.")
    end

    def test_a_quote_settles_by_equality_inclusion_or_span
        question = "Where is the file?"

        assert Candidates.settles?("where is  the file", question)
        assert Candidates.settles?("is the file?", question)
        assert Candidates.settles?("so where is the file? and more", question)
        refute Candidates.settles?("file", question)
        refute Candidates.settles?("", question)
    end
end
