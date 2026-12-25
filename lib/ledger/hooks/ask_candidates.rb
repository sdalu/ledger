# frozen_string_literal: true

require "ledger/text/fold"

module Ledger
    module Hooks
        # The sentences of a message of the user's that may be asks, and
        # whether a quote settles one. A candidate is a heuristic's guess,
        # settled by the session's word (a filed ask or a mark), never by
        # the heuristic itself. The rules, kept simple:
        #
        # - the message is cut into sentences at a line break or after
        #   `.`, `!`, `?` or an ellipsis; fenced code, `>` quoted lines
        #   and markup tags are dropped first;
        # - a sentence of fewer than MIN_SENTENCE characters is no
        #   candidate;
        # - a sentence ending in `?` (closing quotes and brackets
        #   allowed) is a question;
        # - a sentence that is only a poll (POLL: "remains?", "status?",
        #   "what remains?", "eta?") is no candidate, however short or
        #   long its message;
        # - a sentence of at least three words that opens, after an
        #   optional "please" or "s'il te plait", with a verb of
        #   IMPERATIVES (English or French, the user's two languages) is
        #   an imperative.
        module AskCandidates
            MIN_SENTENCE = 8
            # A quote shorter than this settles a candidate only when it
            # is the whole sentence: a stray word is no span of it.
            MIN_SPAN = 8
            # PATS[:poll] of the threads baseline
            # (skills/.claude/notes/threads-baseline/baseline.rb).
            POLL = /\A\s*(remains|status|what\ remains|what('s|\ is)\ left|eta)
                    \b\W*\z/ix
            QUESTION = /\?["')\]»”]*\z/
            POLITE = /\A(?:please|s'il (?:te|vous) pla[iî]t),?\s+/i
            IMPERATIVES = %w[
                add build change check clean commit create delete document
                drop explain file find fix give implement list make merge
                move open print read remove rename replace restart run send
                set show split start stop switch tell update use write
                ajoute change corrige crée cree donne documente
                enlève enleve explique fais fournis lis liste mets
                montre passe regarde remplace renomme répare repare
                retire supprime vérifie verifie écris ecris
                utilise
            ].freeze
            WORDS = Regexp.union(IMPERATIVES.map { /\A#{it}(?![[:alpha:]])/i })
            FENCE = /^```.*?^```[^\n]*$/m
            TAG = /<[^<>\n]+>/
            CUT = /(?<=[.!?…])\s+|\n+/

            module_function

            # The candidate sentences of TEXT, in order.
            def of(text) = sentences(text).select { candidate?(it) }

            # The sentences of TEXT that are only a poll.
            def polls(text) = sentences(text).grep(POLL)

            def sentences(text)
                body = text.to_s.gsub(FENCE, "\n").gsub(TAG, " ")
                body.lines.reject { it.lstrip.start_with?(">") }.join
                    .split(CUT).map(&:strip)
            end

            def candidate?(sentence)
                return false if sentence.size < MIN_SENTENCE ||
                                POLL.match?(sentence)

                QUESTION.match?(sentence) || imperative?(sentence)
            end

            def imperative?(sentence)
                body = sentence.sub(POLITE, "")
                body.split.size >= 3 && WORDS.match?(body)
            end

            # Whether QUOTE is, holds or is held by CANDIDATE, as a
            # reader compares them (folded).
            def settles?(quote, candidate)
                one = Text::Fold.fold(quote)
                other = Text::Fold.fold(candidate)
                return false if one.empty?

                (other.include?(one) && one.size >= MIN_SPAN) ||
                    one.include?(other)
            end
        end
    end
end
