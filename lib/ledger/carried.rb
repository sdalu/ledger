# frozen_string_literal: true

require "ledger"

module Ledger
    # A word the user typed to another session (the carrier) and the
    # carrier relayed, filed by this session on the carrier's own
    # transcript instead of on a message the user wrote here
    # (docs/journal.md, section 4, `word --carried-by`). Nothing is
    # believed that the transcripts do not show: Carried::Check holds the
    # eight conditions, each a refusal that names it.
    #
    #     Carried::Check.new(...).call   # => Carried::Proof, or Refusal
    module Carried
        # The conditions a carried word must meet, by the name a
        # refusal gives.
        CONDITIONS = {
            grant: "1 grant", source: "2 source", typed: "3 typed",
            addressed: "4 addressed", newer: "5 newer than the await",
            reused: "5 consumed once", carrier: "6 carrier",
            unreadable: "8 fail closed"
        }.freeze

        # A carried word refused, naming the condition it failed. It
        # writes no `refusal` outcome of its own: the command records the
        # `words.carried-refused` row (WordCarried).
        class Refusal < Refused
            attr_reader :condition

            def initialize(condition, why)
                @condition = condition
                super("carried word refused, condition " \
                      "#{CONDITIONS.fetch(condition)}: #{why}",
                      rule: "carried-word", recorded: false)
            end
        end

        def self.refuse(condition, why) = raise(Refusal.new(condition, why))

        # What the command files a carried word for: the piece refs and
        # the words (`drop`, `commit`...), the names the ledger answers
        # to in a message, its id, and since when its pieces ask (ms).
        Target = Data.define(:refs, :words, :names, :ledger_id, :since)

        # What an accepted carried word is: the carrier's session id and
        # the message's id, time (ms) and text, the carrier's transcript
        # file and the name the user's grant gave the carrier.
        Proof = Data.define(:session, :message, :at, :path, :text, :name) do
            # The provenance filed with a decision.
            def note
                "carried by #{session}, message #{message}, #{stamp}, #{path}"
            end

            def stamp = Time.at(at / 1000.0).utc.strftime("%Y-%m-%dT%H:%M:%SZ")
        end
    end
end
