# frozen_string_literal: true

require "json"

require "ledger/derive"
require "ledger/event_rows"
require "ledger/ledger_seen"
require "ledger/moved_since"
require "ledger/render/json"
require "ledger/series"

module Ledger
    # What the viewer and the hooks read (docs/journal.md, section 6):
    # one ledger of the journal as its JSON v1 document, derived values
    # taken from Derive at the time NOW.
    #
    #     doc = Ledger::Read.ledger(journal, "/work/alpha/LEDGER.md")
    #     doc = Ledger::Read.ledger(journal, 3)       # by id, live or closed
    #     Ledger::Read.parse(text)                    # a document's text
    module Read
        SCHEMA = Render::Json::SCHEMA

        module_function

        # What a write of a piece says of its claim, read by the journal
        # (the row's snapshots are a piece's text): time, row, claimed_by
        # before and after.
        CLAIM_COLUMNS = [
            :at, :row_id,
            Sequel.lit("json_extract(before, '$.claimed_by')").as(:was),
            Sequel.lit("json_extract(after, '$.claimed_by')").as(:held)
        ].freeze

        # REF is an address (a live ledger) or an Integer (a ledger id).
        # SINCE (ms) adds `moved_since`: what moved after it (MovedSince).
        def ledger(journal, ref, now: Write.now, since: nil)
            row = ref.is_a?(Integer) ? by_id(journal, ref) : journal.ledger(ref)
            document(journal.db, row[:id], now:, since:)
        end

        # The index document: every ledger of the journal, live and closed.
        def index(journal, now: Write.now)
            db = journal.db
            parts = db[:ledgers].select_map(:id).map do |id|
                snapshot = Snapshot.read(db, id)
                Render::Json::Part.new(
                    snapshot:, derive: Derive.read(db, snapshot, now:),
                    updated_at: updated_at(db, snapshot)
                )
            end
            seen(db, Render::Json.index(parts))
        end

        # INDEX with each ledger's `seen_at`.
        def seen(db, index)
            seen = LedgerSeen.all(db)
            ledgers = index[:ledgers].map do |entry|
                entry.merge(seen_at: Render::Json.time(seen[entry[:id]]))
            end
            index.merge(ledgers:)
        end

        def by_id(journal, id) = journal.ledger_by_id(id)

        def document(db, ledger_id, now: Write.now, since: nil)
            snapshot = Snapshot.read(db, ledger_id)
            derive = Derive.read(db, snapshot, now:)
            doc = Render::Json.ledger(snapshot, derive, context(db, snapshot))
            seen = Render::Json.time(LedgerSeen.at(db, ledger_id))
            doc = doc.merge(ledger: doc[:ledger].merge(seen_at: seen))
            return doc unless since

            doc.merge(moved_since: moved(db, snapshot, since))
        end

        # What moved after SINCE (ms), the times as the document gives them.
        def moved(db, snapshot, since)
            found = MovedSince.read(db, snapshot, since)
            { since: Render::Json.time(since),
              **found.transform_values do |items|
                  items.map { it.merge(at: Render::Json.time(it[:at])) }
              end }
        end

        # A document's text as a Hash; Refused when its schema is not
        # the one this reader knows.
        def parse(text) = accept(JSON.parse(text))

        def accept(document)
            schema = document.is_a?(Hash) ? document["schema"] : nil
            return document if schema == SCHEMA

            raise Refused, "JSON schema #{schema.inspect}: this reader " \
                           "knows #{SCHEMA}"
        end

        def context(db, snapshot)
            Render::Json::Context.new(
                updated_at: updated_at(db, snapshot),
                sizes: sizes(db, snapshot.ledger_id),
                events: events(db, snapshot),
                claims: claims(db, snapshot.ledger_id),
                spent: Series.spent(db, snapshot.ledger_id)
            )
        end

        # {picture id => bytes}: the lengths, never the blobs. The length
        # of the blob is read from its record's header; the `size` column
        # lies after the blob, and reading it walks every overflow page.
        def sizes(db, ledger_id)
            db[:pictures].join(:picture_blobs, sha256: :sha256)
                         .where(ledger_id:)
                         .select_map([Sequel[:pictures][:id],
                                      Sequel.function(:length, :bytes)
                                            .as(:size)]).to_h
        end

        # The last event's time.
        def updated_at(db, snapshot)
            db[:events].where(ledger_id: snapshot.ledger_id).max(:at)
        end

        # {id => {at:, actor:}} of the events the rows name: the briefs,
        # the returns, the assessments, the gates, the reports and the
        # takes.
        def events(db, snapshot)
            ids = %i[piece_briefs piece_returns piece_assessments piece_gates
                     piece_reports piece_diffs]
                  .flat_map { |table| snapshot[table].map { it[:event_id] } }
            ids += snapshot.inbox_entries.filter_map { it[:taken_id] }
            db[:events].where(id: ids).select(:id, :at, :actor).all
                       .to_h { [it[:id], it.slice(:at, :actor)] }
        end

        # {piece id => ms}: the event that gave the piece to the session
        # holding it now.
        def claims(db, ledger_id)
            writes = EventRows.of(db, ledger_id, "pieces")
            rows = writes.select_map(CLAIM_COLUMNS)
            rows.each_with_object({}) do |(at, row_id, was, held), out|
                out[row_id] = at if held && held != was
                out.delete(row_id) unless held
            end
        end
    end
end
