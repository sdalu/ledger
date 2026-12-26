# frozen_string_literal: true

module Ledger
    # What one written row says of an item, for MovedSince: the item's
    # code, one short phrase for the change, and whether the change asks
    # something of the user that is still asked in the ledger as it is now
    # (SNAPSHOT).
    class MovedPhrase
        # The item tables the events carry, and each code's letter.
        ITEMS = { "goals" => "G", "pieces" => "P", "questions" => "O",
                  "criteria" => "D", "constraints" => "C", "facts" => "F",
                  "decisions" => "X", "asks" => "U",
                  "noticed" => "Z" }.freeze
        # The tables that hang off a piece or a question: the column that
        # names the owner, and the phrase of a row filed (`updated` for
        # any other write of it).
        OWNED = {
            "piece_awaits" => [:piece_id, nil],
            "piece_briefs" => [:piece_id, "brief filed"],
            "piece_returns" => [:piece_id, "returned"],
            "piece_assessments" => [:piece_id, "dispatch announced"],
            "piece_gates" => [:piece_id, "gate recorded"],
            "piece_reports" => [:piece_id, "report filed"],
            "piece_diffs" => [:piece_id, "diff recorded"],
            "piece_commits" => [:piece_id, "commit recorded"],
            "piece_scopes" => [:piece_id, nil],
            "piece_criteria" => [:piece_id, nil],
            "piece_links" => [:piece_id, nil],
            "question_choices" => [:question_id, nil],
            "question_items" => [:question_id, nil],
            "question_sees" => [:question_id, nil]
        }.freeze
        OWNER_TABLES = { piece_id: "pieces", question_id: "questions" }.freeze
        # What a row says of itself when one of these is set by the write.
        ENDED = %w[closed_at done_at retired_at].freeze
        # The column that names what a table's update became.
        NAMED = { "pieces" => "status", "criteria" => "mark" }.freeze
        MARKS = { "x" => "met", "-" => "not met", " " => "unmarked" }.freeze

        def initialize(snapshot)
            @snapshot = snapshot
            @numbers = OWNER_TABLES.values.to_h do |table|
                [table, snapshot[table.to_sym].to_h { [it[:id], it[:n]] }]
            end
        end

        # The MovedSince::Change of the row of TABLE written at AT (ms),
        # BEFORE and AFTER being its columns as the write found and left
        # them (nil: absent); nil when the table is no item's.
        def of(table, before, after, at)
            row = after || before
            code = code(table, row) or return

            phrase, for_you = say(table, before, after, row)
            MovedSince::Change.new(code:, phrase:, at:, for_you:,
                                   added: before.nil? && ITEMS.key?(table))
        end

        private

        def code(table, row)
            letter = ITEMS[table]
            return "#{letter}#{row[table == "noticed" ? "id" : "n"]}" if letter

            owner = OWNED[table]&.first or return
            owning = OWNER_TABLES.fetch(owner)
            number = @numbers[owning][row[owner.to_s]] or return
            "#{owning == "pieces" ? "P" : "O"}#{number}"
        end

        # [phrase, whether it is for the user].
        def say(table, before, after, row)
            return awaits(before, after, row) if table == "piece_awaits"
            return ask(before, after, row) if table == "asks"
            return question(before, after, row) if table == "questions" &&
                                                   before.nil?

            [phrase(table, before, after), false]
        end

        def phrase(table, before, after)
            return "removed" unless after
            return filed(table) unless before

            changed(table, before, after)
        end

        def filed(table) = OWNED.fetch(table, [nil, "added"])[1] || "updated"

        def changed(table, before, after)
            return "updated" if OWNED.key?(table)

            became(table, before, after) || ended(before, after) || "edited"
        end

        # What a piece's status or a criterion's mark became; nil when it
        # did not move.
        def became(table, before, after)
            key = NAMED[table] or return
            return if before[key] == after[key]
            return MARKS.fetch(after[key]) if table == "criteria"

            "#{before[key]} → #{after[key]}"
        end

        def ended(before, after)
            ENDED.find { before[it].nil? && !after[it].nil? }
                 &.delete_suffix("_at")
        end

        # A word the user owes, still owed while its row stands.
        def awaits(before, after, row)
            return ["your word taken", false] unless after
            return ["updated", false] if before

            owed = @snapshot.piece_awaits.any? { it[:id] == row["id"] }
            ["your word: #{row["word"]}", owed]
        end

        # An ask answered stays for the user until it is read.
        def ask(before, after, row)
            return [phrase("asks", before, after), false] unless
                answered?(before, after)

            now = @snapshot.asks.find { it[:id] == row["id"] }
            ["answered", now&.fetch(:state) == "answered"]
        end

        def answered?(before, after)
            after&.fetch("state") == "answered" &&
                before&.fetch("state") != "answered"
        end

        # A question asked, for the user while it is open.
        def question(_before, _after, row)
            now = @snapshot.questions.find { it[:id] == row["id"] }
            open = now && now[:closed_at].nil?
            [open ? "asked" : "asked, then closed", open]
        end
    end
end
