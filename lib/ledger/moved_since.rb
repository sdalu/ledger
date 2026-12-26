# frozen_string_literal: true

require "json"

require "ledger/event_rows"
require "ledger/moved_phrase"
require "ledger/tree"

module Ledger
    # What moved in a ledger since a time, read from the events (the rows
    # each event wrote) and the trigger outcomes, never from the `tree`
    # rows' `touched_at`, which a write of the user's own pieces moves too.
    # Each item that changed comes once, as `{code, title, change, at}`,
    # newest first, in one of two lists: `for_you` (what asks something of
    # the user and still does: a question asked and still open, a piece
    # put to the user's word that still awaits it, an ask answered and not
    # yet read, a trigger fired) and `moved` (everything else, with the
    # change that added it, else its latest, in one short phrase). An item
    # with a change for the user is in `for_you` only.
    #
    #     Ledger::MovedSince.read(db, snapshot, since_ms)
    #     # => {for_you: [{code: "O3", title: "…", change: "asked", at: ms}],
    #     #     moved: [...]}
    module MovedSince
        FIRED = "triggers.fired"
        # The one-line items Tree.titles does not name: the table and the
        # column of their words.
        LINES = { "D" => %i[criteria text], "C" => %i[constraints text],
                  "F" => %i[facts text], "X" => %i[decisions body] }.freeze
        COLUMNS = [Sequel[:events][:at], Sequel[:event_rows][:tbl],
                   Sequel[:event_rows][:before],
                   Sequel[:event_rows][:after]].freeze

        # One change of an item: its CODE, the PHRASE saying it, the time
        # AT (ms), whether it is FOR_YOU and whether it ADDED the item.
        Change = Data.define(:code, :phrase, :at, :for_you, :added)

        module_function

        # {for_you: [...], moved: [...]} of SNAPSHOT's ledger since SINCE
        # (ms); each entry is `{code:, title:, change:, at:}`, `at` in ms.
        def read(db, snapshot, since)
            titles = titles(snapshot)
            changes = written(db, snapshot, since) + fired(db, snapshot, since)
            items = changes.group_by(&:code).map { entry(it, titles) }
            for_you, moved = items.partition { it.delete(:for_you) }
            { for_you: newest(for_you), moved: newest(moved) }
        end

        # The words that name each item: Tree.titles, and the text of the
        # one-line items it leaves out.
        def titles(snapshot)
            LINES.each_with_object(Tree.titles(snapshot)) do |(kind, rows), out|
                table, column = rows
                snapshot[table].each { out["#{kind}#{it[:n]}"] = it[column] }
            end
        end

        def newest(items) = items.sort_by { [-it[:at], it[:code]] }

        # The entry of the item whose CHANGES are given: the one that is
        # for the user, else the one that added it, else the latest.
        def entry((code, changes), titles)
            shown = changes.find(&:for_you) || changes.find(&:added) ||
                    changes.max_by(&:at)
            { code:, title: titles[code], change: shown.phrase,
              at: changes.map(&:at).max, for_you: shown.for_you }
        end

        def written(db, snapshot, since)
            rows = EventRows.of(db, snapshot.ledger_id)
                            .where(Sequel[:events][:at] > since)
                            .select(*COLUMNS).all
            phrases = MovedPhrase.new(snapshot)
            rows.filter_map { change(it, phrases) }
        end

        def change(row, phrases)
            before = JSON.parse(row[:before]) if row[:before]
            after = JSON.parse(row[:after]) if row[:after]
            return if before == after

            phrases.of(row[:tbl], before, after, row[:at])
        end

        # The `triggers.fired` rows of the ledger since SINCE, as changes
        # of the piece or question they name.
        def fired(db, snapshot, since)
            rows = db[:outcomes].where(kind: "threads", rule: FIRED,
                                       ledger_id: snapshot.ledger_id)
                                .where { at > since }.exclude(ref: nil)
            rows.select_map(%i[ref at]).map do |ref, at|
                Change.new(code: ref, phrase: "trigger fired", at:,
                           for_you: true, added: false)
            end
        end
    end
end
