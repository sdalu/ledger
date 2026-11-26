# frozen_string_literal: true

require "ledger/waker"

module Ledger
    module Waker
        # Which session a ledger is woken through: the most recent of
        # those linked to it, by the latest of its start (sessions.at)
        # and its last stop (session_stops.at), the greatest session id
        # on a tie. An older session is never a candidate for the ledger.
        class Recent
            def initialize(db)
                @db = db
            end

            # session_id => the ledger ids among LEDGER_IDS it is the most
            # recent session of.
            def sessions(ledger_ids)
                latest = links(ledger_ids).group_by { it[:ledger_id] }
                                          .transform_values do |rows|
                    rows.max_by { recency(it) }
                end
                latest.group_by { |_, row| row[:session_id] }
                      .transform_values { |pairs| pairs.map(&:first).sort }
            end

            private

            # The (session, ledger) links of LEDGER_IDS, with each
            # session's start (started) and last stop (stopped, or nil).
            def links(ledger_ids)
                @db[:session_ledgers]
                    .where(ledger_id: ledger_ids)
                    .join(:sessions, session_id: :session_id)
                    .left_join(:session_stops, session_id: :session_id)
                    .select(Sequel[:session_ledgers][:session_id],
                            Sequel[:session_ledgers][:ledger_id],
                            Sequel[:sessions][:at].as(:started),
                            Sequel[:session_stops][:at].as(:stopped))
                    .all
            end

            def recency(row)
                [[row[:started], row[:stopped]].compact.max, row[:session_id]]
            end
        end
    end
end
