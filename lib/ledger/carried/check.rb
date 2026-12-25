# frozen_string_literal: true

require "ledger/carried"
require "ledger/carried/addressing"
require "ledger/carried/carrier"
require "ledger/carried/grants"
require "ledger/carried/source"
require "ledger/carried/used"

module Ledger
    module Carried
        # The conditions of a carried word (docs/journal.md, section 4),
        # checked in this order, the first failure refused with its name:
        #
        # - grant: the user said `@NAME carry my word` and has not taken
        #   it back; carrier: the peer messages of NAME in this session's
        #   transcript come, by the journal's `sessions` table, from the
        #   session id the command names.
        # - source and typed: the word is the record with the message's id
        #   in that session's own transcript, a prompt the user typed
        #   there (Source); the grant is older than it.
        # - addressed: it names the ledger and each piece and word.
        # - newer than the await of the pieces, and not consumed before.
        #
        # An input unreadable, ambiguous or duplicated is a refusal too.
        class Check
            # INPUT of what this session holds: the journal's DB, the ENV
            # naming the transcripts, the user's MESSAGES [[ms, text]]
            # here and the RECORDS of this session's transcript.
            Input = Data.define(:db, :env, :messages, :records)

            def initialize(input, target, session:, message:)
                @in = input
                @target = target
                @session = session
                @message = message
            end

            # -> the Proof; Refusal when a condition fails.
            def call
                name, grant, row = standing
                found = Source.find(@in.env, row, @message)
                older!(name, grant, found)
                Addressing.check!(found.text, @target)
                Used.check!(@in.db, @target, found.at, @message)
                Proof.new(session: @session, message: @message, at: found.at,
                          path: found.path, text: found.text, name:)
            end

            private

            def events = @events ||= Grants.events(@in.messages)

            # [name, the grant standing for it, the carrier's sessions row].
            def standing
                none = "no message of the user's in this session's " \
                       "transcript says @NAME carry my word"
                Carried.refuse(:grant, none) if events.empty?
                hits = Carrier.bound(@in, events.map(&:name).uniq, @session,
                                     @message)
                hits.each { revoked!(it.first) }
                name, row = hits.first
                [name, Grants.last(events, name), row]
            end

            def revoked!(name)
                return unless Grants.last(events, name).kind == :revoke

                Carried.refuse(:grant, "@#{name} was revoked")
            end

            def older!(name, grant, found)
                return if grant.at < found.at

                Carried.refuse(:grant, "the grant of @#{name} is not older " \
                                       "than the word")
            end
        end
    end
end
