# frozen_string_literal: true

require_relative "give_all_summary"
require_relative "reading"
require_relative "terms"

module LedgerViewer
    module Render
        # The pieces owed a word, grouped by the words they await, in
        # the page's order of each group's first piece: the sets that the
        # band's Waiting on you panel gives one word to in one request.
        module Groups
            module_function

            # {[words] => [pieces]} for every set of two or more pieces
            # awaiting the same words, whatever their order; a set with
            # `other` is not one a click can give.
            def of(owing)
                grouped = owing.group_by do |piece|
                    Reading.words(piece).map(&:first).sort
                end
                grouped.reject! do |set, pieces|
                    set.include?("other") || pieces.length < 2
                end
                grouped.values.to_h do |pieces|
                    [Reading.words(pieces.first).map(&:first), pieces]
                end
            end

            # The groups of `reading` as the page's data: the words, their
            # labels, the pieces and what Send all would do (GiveAllSummary).
            def data(reading)
                of(reading.unsent_words).map do |names, pieces|
                    { words: names,
                      labels: names.map { Terms::WORD_LABEL.fetch(it) },
                      refs: pieces.map { it["id"] },
                      summary: GiveAllSummary.of(pieces, names)
                                             .except(:rows) }
                end
            end
        end
    end
end
