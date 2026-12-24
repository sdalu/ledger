# frozen_string_literal: true

# The user's series words (docs/journal.md, section 1): one word naming a
# series of pieces that will await it later ("commit P7 P4 P5 P3, push"),
# one row per piece named. The rows of one series share `event_id`, the
# event that filed it, and `position` orders them as the user named them.
# `decision_id` is the decision by user the commit word became when its
# piece awaited it under a green gate stamp; `dropped_at` the time a close
# dropped what was still pending.

Sequel.migration do
    change do
        create_table(:series_words) do
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            foreign_key :event_id, :events, null: false
            Integer :position, null: false
            foreign_key :piece_id, :pieces, null: false
            String :words, null: false # commit, push or commit,push
            String :quote, null: false # the user's message
            foreign_key :decision_id, :decisions
            Bignum :dropped_at
            unique %i[event_id piece_id]
            constraint :series_words_words,
                       words: %w[commit push commit,push]
            constraint :series_words_quote, "quote <> ''"
        end
    end
end
