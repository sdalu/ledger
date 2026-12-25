# frozen_string_literal: true

module Ledger
    # Facts and noticed lines that expire on a named event, and retire
    # (docs/journal.md, section 1). An expiry is `P<n>:commit` (a commit
    # recorded on that piece) or `P<n>:verified` (that piece set
    # verified): the piece by its row (renumber follows) and the kind.
    # The write that records the event marks the lines naming it done
    # with its own event's id. A line done or retired is not live: it
    # leaves `show`, the checks, the brief, the JSON the viewer reads,
    # and stays in the history and in `show --all`.
    module Expiry
        EVENT = /\AP(?<n>[1-9]\d*):(?<kind>commit|verified)\z/
        FORM = "--until takes P<n>:commit or P<n>:verified (or an empty " \
               "value to clear it)"
        TABLES = %i[facts noticed].freeze
        NONE = { until_piece_id: nil, until_kind: nil }.freeze

        module_function

        # The columns `--until TEXT` sets: nothing for a nil TEXT, the
        # cleared pair for an empty one. Refused (nothing written) for
        # any other form, an unknown piece, or an event the piece has
        # already reached.
        def columns(change, db, text)
            return {} if text.nil?
            return NONE if text.strip.empty?

            text = text.strip
            match = EVENT.match(text) or
                raise Refused, "--until #{text}: #{FORM}"
            piece = piece(change, match[:n], text)
            reached!(db, piece, match[:kind], text)
            { until_piece_id: piece[:id], until_kind: match[:kind] }
        end

        # Marks done, with the write's event, the live lines of the
        # ledger that wait for KIND on the piece row PIECE_ID.
        def fire(change, db, piece_id, kind)
            TABLES.each do |table|
                ids = db[table].where(ledger_id: change.ledger_id,
                                      until_kind: kind,
                                      until_piece_id: piece_id,
                                      done_event_id: nil,
                                      retired_event_id: nil).select_map(:id)
                ids.each do |id|
                    change.update(table, id, done_event_id: change.event_id)
                end
            end
        end

        # What a write of the piece row PIECE_ID recorded: `commit` when
        # COMMITS commits were added, `verified` when its status became
        # it from OLD_STATUS; the lines waiting for them are done.
        def record(change, db, piece_id, old_status, commits)
            fire(change, db, piece_id, "commit") if commits.positive?
            status = db[:pieces].where(id: piece_id).get(:status)
            return unless status == "verified" && old_status != status

            fire(change, db, piece_id, "verified")
        end

        # The piece P<n> of the write's ledger.
        def piece(change, n, text)
            change.resolve("P#{n}").last
        rescue Unknown
            raise Refused, "--until #{text}: no P#{n} in this ledger"
        end

        def reached!(db, piece, kind, text)
            reached = if kind == "commit"
                          db[:piece_commits].where(piece_id: piece[:id]).any?
                      else
                          piece[:status] == "verified"
                      end
            return unless reached

            raise Refused, "--until #{text}: P#{piece[:n]} is already past " \
                           "it, the line would expire at once"
        end

        # Whether a row is live: neither done nor retired. A row of a
        # table without the columns is live.
        def live?(row) = row[:done_event_id].nil? && row[:retired_event_id].nil?

        # What a line says of its expiry, for `show` and the JSON, only
        # the parts it has: until, done (E<n>), retired (E<n>) and why.
        def state(snapshot, row)
            piece = row[:until_piece_id] &&
                    snapshot.pieces.find { it[:id] == row[:until_piece_id] }
            { until: piece && "P#{piece[:n]}:#{row[:until_kind]}",
              done: row[:done_event_id]&.then { "E#{it}" },
              retired: row[:retired_event_id]&.then { "E#{it}" },
              why: row[:retired_why] }.compact
        end

        # The mark `show --all` puts after a line that is not live.
        def mark(row)
            if row[:retired_event_id]
                " [retired E#{row[:retired_event_id]}: #{row[:retired_why]}]"
            elsif row[:done_event_id]
                " [done E#{row[:done_event_id]}]"
            end
        end
    end
end
