# frozen_string_literal: true

require "ledger/carried"
require "ledger/carried/lines"
require "ledger/carried/peers"
require "ledger/carried/source"
require "ledger/transcript"

module Ledger
    module Carried
        # Which sessions the names the user granted stand for: the peer
        # messages of this session's transcript name their sender and
        # socket, and the `sessions` table says which session id held
        # that socket. One row is that session; several (a pid reused)
        # are told apart by the transcript that holds the message, which
        # must be exactly one.
        module Carrier
            module_function

            # [[name, sessions row]] of the peer messages of the NAMED
            # that come from the session id SESSION; Refusal when none.
            # INPUT is what the session holds (Check::Input), MESSAGE the
            # word's id.
            def bound(input, named, session, message)
                peers = Peers.read(input.records).select do |peer|
                    named.include?(peer.name)
                end
                none = "no peer message of #{named.join(", ")} in this " \
                       "session's transcript"
                Carried.refuse(:carrier, none) if peers.empty?
                rows = rows(input, peers, message)
                hits = rows.select { |_, row| row[:session_id] == session }
                return hits unless hits.empty?

                Carried.refuse(:carrier, other(rows, peers, session))
            end

            def rows(input, peers, message)
                peers.filter_map do |peer|
                    row = resolve(input.db, peer, input.env, message)
                    [peer.name, row] if row
                end
            end

            def other(rows, peers, session)
                if rows.empty?
                    "no sessions row holds the socket of #{peers.first.name}"
                else
                    "the peer messages of #{peers.first.name} come from " \
                        "another session than #{session}"
                end
            end

            # The row of PEER's socket: the only one, else the one whose
            # transcript holds MESSAGE; nil when the socket has none.
            def resolve(db, peer, env, message)
                rows = Peers.rows(db, peer)
                return rows.first if rows.size <= 1

                held = rows.select { holds?(env, it, message) }
                return held.first if held.one?

                Carried.refuse(:carrier, "#{rows.size} sessions share the " \
                                         "socket of #{peer.name} and " \
                                         "#{held.size} transcripts hold " \
                                         "#{message}: ambiguous")
            end

            # Whether the transcript of the session ROW holds exactly one
            # record with the id MESSAGE.
            def holds?(env, row, message)
                name = "#{row[:session_id]}.jsonl"
                dir = Source.dir(row[:cwd])
                path = File.join(Transcript.projects(env), dir, name)
                return false unless File.file?(path)

                Lines.read(path, message).one? { it["uuid"] == message }
            end
        end
    end
end
