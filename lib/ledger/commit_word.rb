# frozen_string_literal: true

require "ledger/text/awaits"

module Ledger
    # The user's commit word on a piece, read from the decisions `word`
    # files: a decision by user whose body is `P<n>: "WORDS"`, WORDS
    # naming commit, with a led_to edge to the piece. The edge's event
    # says who filed it. A merge word is read the same way (WORDS naming
    # merge): it lets a `git merge` land its commits, and the merge
    # commit then spends it as a commit does.
    module CommitWord
        BODY = /\AP[1-9]\d*: "(?<words>[^"]*)"/
        COMMIT = %w[commit].freeze
        MERGE = %w[commit merge].freeze

        module_function

        # The led_to links of SNAPSHOT that file on PIECE one of the
        # WORDS: commit alone by default, MERGE for a merge.
        def links(snapshot, piece, words = COMMIT)
            snapshot.links.select do |link|
                link[:kind] == "led_to" && link[:to_kind] == "P" &&
                    link[:to_row] == piece[:id] &&
                    word?(decision(snapshot, link[:from_row]), words)
            end
        end

        # Whether PIECE was given one of the WORDS.
        def given?(snapshot, piece, words = COMMIT)
            links(snapshot, piece, words).any?
        end

        def decision(snapshot, id)
            snapshot.decisions.find { it[:id] == id }
        end

        # Whether the decision ROW is the user's, naming one of WORDS.
        def word?(row, words)
            return false unless row && row[:by] == "user"

            given = BODY.match(row[:body])&.[](:words).to_s
            Text::Awaits.split(given).map(&:strip).intersect?(words)
        end
    end
end
