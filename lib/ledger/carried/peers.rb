# frozen_string_literal: true

require "ledger/carried"
require "ledger/carried/lines"

module Ledger
    module Carried
        # Who a name is: the peer messages of this session's transcript
        # carry the sender's name and socket (origin.name, origin.from),
        # and the journal's `sessions` table says which session id held
        # that socket. Pids are reused, so the row taken is the latest
        # one at or before the message.
        module Peers
            Peer = Data.define(:name, :socket, :at)

            module_function

            # The peer messages of RECORDS (a transcript's), as Peer.
            def read(records)
                records.filter_map do |record|
                    origin = record["origin"]
                    next unless record["type"] == "user" &&
                                origin.is_a?(Hash) && origin["kind"] == "peer"

                    at = Lines.time(record) or next
                    Peer.new(origin["name"].to_s.downcase,
                             origin["from"].to_s.delete_prefix("uds:"), at)
                end
            end

            # The `sessions` rows of PEER's socket, whatever their time:
            # a session's row is rewritten at each of its writes, so it
            # may be later than the message it sent.
            def rows(db, peer)
                return [] if peer.socket.empty?

                db[:sessions].where(socket: peer.socket).order(:at).all
            end
        end
    end
end
