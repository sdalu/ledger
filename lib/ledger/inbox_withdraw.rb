# frozen_string_literal: true

module Ledger
    # The user takes back an entry the viewer sent (docs/journal.md,
    # section 4): the one write of the viewer that removes a row. The
    # entry goes only while no session has taken it, and only for the
    # viewer account that sent it. The check and the delete are one
    # `BEGIN IMMEDIATE` write, as every take is, so a take and a withdraw
    # of one entry are two writes in a line: the one that comes second
    # finds what the first did and is refused with its reason. The write
    # is an event like any other (`withdraw`, summary `withdrew N<n>`);
    # `undo` puts the entry back.
    #
    #     InboxWithdraw.call(journal, address, "N4", actor: "viewer:anna")
    module InboxWithdraw
        ENTRY = /\AN([1-9]\d*)\z/
        TIME = "%Y-%m-%dT%H:%M:%S"

        module_function

        # The entry ID of the ledger at ADDRESS removed; Refused when it
        # is unknown, withdrawn before, sent by another, or taken.
        def call(journal, address, id, actor:)
            n = ENTRY.match(id.to_s)&.[](1)&.to_i or
                raise Refused, "an entry is N<n>, not #{id.inspect}"
            Write.run(journal, address, "withdraw", [id], actor:) do |change|
                remove(change, row(change, n, id), id, actor)
            end
            id
        end

        # ROW, the entry ID, deleted when ACTOR sent it and no session
        # has taken it.
        def remove(change, row, id, actor)
            sent_by!(change, row, id, actor)
            taken!(change, row, id)
            change.delete(:inbox_entries, row[:id])
            change.summary = "withdrew #{id}"
        end

        # The entry's row; Refused with the reason it is not there.
        def row(change, n, id)
            found = change.db[:inbox_entries].where(ledger_id: change.ledger_id,
                                                    n:).first
            return found if found
            raise Refused, "#{id} was withdrawn already" if
                withdrawn?(change, id)

            raise Refused, "no inbox entry #{id}"
        end

        def withdrawn?(change, id)
            change.db[:events].where(ledger_id: change.ledger_id,
                                     command: "withdraw",
                                     summary: "withdrew #{id}").any?
        end

        # Refused when the entry was sent by another actor than ACTOR.
        def sent_by!(change, row, id, actor)
            sender = change.db[:event_rows].join(:events, id: :event_id)
                           .where(tbl: "inbox_entries", row_id: row[:id],
                                  before: nil)
                           .get(Sequel[:events][:actor])
            return if sender == actor

            raise Refused, "#{id} was sent by #{sender}: only its sender " \
                           "withdraws it"
        end

        # Refused when a session has taken the entry, naming it.
        def taken!(change, row, id)
            return unless row[:taken_id]

            event = change.db[:events].where(id: row[:taken_id]).first
            at = Time.at(event[:at] / 1000).strftime(TIME)
            raise Refused, "#{id} is already taken by #{event[:actor]} at " \
                           "#{at}: it is filed"
        end
    end
end
