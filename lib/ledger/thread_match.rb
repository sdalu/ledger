# frozen_string_literal: true

require "ledger/derive"
require "ledger/snapshot"
require "ledger/thread_words"
require "ledger/tree"

module Ledger
    # Which live thread of which place a message looks like: the words of
    # a text (ThreadWords) shared with the words of each live item of
    # every live ledger of the journal, an item being a goal, a piece not
    # settled or given up, or an open question. An item's words are its
    # title, its next step (Tree.next_step) and the title of the goal it
    # sits under; its score is how many significant words it shares with
    # the text.
    #
    # A thread of another place is named only when its score reaches
    # THRESHOLD, beats the best score in the text's own place by MARGIN,
    # and no other place holds a thread of the same score: a tie between
    # two other places names neither.
    #
    #     ThreadMatch.new(db).call("/work/alpha", "fix the parser bug")
    #     # => Match(place: "/work/beta", code: "P3", ..., here: 1)
    class ThreadMatch
        THRESHOLD = 2
        MARGIN = 1

        # One thread: its place, ledger address, code and title, the words
        # it shares with the text, and the best score of the text's own
        # place (0 until the match is chosen).
        Match = Data.define(:place, :address, :code, :title, :shared,
                            :here) do
            def score = shared.size
        end

        Candidate = Data.define(:place, :address, :code, :title, :words)

        def initialize(db)
            @db = db
        end

        # The Match of TEXT typed at PLACE, or nil.
        def call(place, text)
            words = ThreadWords.of(text)
            return if words.empty?

            here, others = scores(words).partition { it.place == place }
            top = others.max_by(&:score)
            return unless top

            here = here.map(&:score).max.to_i
            top.with(here:) if clear?(top, others, here)
        end

        private

        # Whether TOP, the best of OTHERS, clears the threshold, beats HERE
        # by the margin and is alone at its score among the places.
        def clear?(top, others, here)
            top.score >= [THRESHOLD, here + MARGIN].max &&
                others.none? { it.score == top.score && it.place != top.place }
        end

        # The Match of every live item sharing a word with WORDS.
        def scores(words)
            candidates.filter_map do |item|
                shared = item.words & words
                next if shared.empty?

                Match.new(place: item.place, address: item.address,
                          code: item.code, title: item.title, shared:, here: 0)
            end
        end

        # Every live item of every live ledger.
        def candidates
            rows = @db[:ledgers].where(closed_at: nil).order(:place, :name)
            rows.flat_map { items(it) }
        end

        def items(row)
            snapshot = Snapshot.read(@db, row[:id])
            address = Address.of(row).to_s
            titles = Tree.titles(snapshot)
            live(snapshot).map do |id|
                Candidate.new(place: row[:place], address:, code: id,
                              title: titles[id],
                              words: words(snapshot, titles, id))
            end
        end

        # The words of the item ID: its title, next step and goal's title.
        def words(snapshot, titles, id)
            above = Tree.above(Tree.read(snapshot), id).drop(1)
            goal = above.find { it.start_with?("G") }
            ThreadWords.of([titles[id], Tree.next_step(snapshot, id),
                            titles[goal]].join(" "))
        end

        # The ids of the goals, the pieces not settled or given up and the
        # open questions.
        def live(snapshot)
            goals = snapshot.goals.map { Tree.id("G", it) }
            pieces = snapshot.pieces.reject { gone?(it) }
                             .map { Tree.id("P", it) }
            questions = snapshot.questions.select { it[:closed_at].nil? }
                                .map { Tree.id("O", it) }
            goals + pieces + questions
        end

        def gone?(piece)
            (Derive::SETTLED + Derive::GONE).include?(piece[:status])
        end
    end
end
