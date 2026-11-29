# frozen_string_literal: true

module LedgerViewer
    module Render
        module Standing
            # The numbers the tiles and the head show: a question already
            # answered is the session's turn, not the user's, until filed.
            Figures = Data.define(:asks, :sent, :words_sent, :preparing, :out,
                                  :blocked, :planned, :deferred, :flying,
                                  :crit_met, :crit, :verified, :pieces,
                                  :kept, :waits) do
                # What was sent, by kind: '2 answers', '1 word', '1 answer
                # and 2 words'; nil when nothing was.
                def sent_text
                    kinds = [[sent, "answer"], [words_sent, "word"]]
                    said = kinds.select { it.first.positive? }.map do |n, kind|
                        "#{n} #{kind}#{"s" if n > 1}"
                    end
                    said.join(" and ") unless said.empty?
                end
            end
        end
    end
end
