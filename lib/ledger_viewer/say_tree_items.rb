# frozen_string_literal: true

module LedgerViewer
    # The items of the ledger's JSON v1 document a tree action names
    # (SayTree): which row an item code is, and whether it is done,
    # dropped or given up.
    module SayTreeItems
        # A piece that is no more a thread.
        GONE = %w[dropped obsolete].freeze
        # The method that lists the rows of each letter of an item; a
        # noticed line is an item once the tree holds it.
        ROWS = { "P" => :pieces, "O" => :questions_all, "U" => :ask_rows,
                 "G" => :goal_rows, "Z" => :tree_list }.freeze

        private

        # [letter, row] of the item CODE of this ledger; 409 when the
        # action does not take its letter. The row is nil for no such item.
        def item_of(code, kind)
            letter = code[0]
            unless kind.items.include?(letter)
                refuse(409, "#{code} is not an item this action takes: " \
                            "#{kind.items.map { "#{it}<n>" }.join(", ")}.")
            end
            [letter, thread_row(code)]
        end

        # The row of an item, whatever it is now; nil when this ledger has
        # no such item (another ledger's code is none of this one's).
        def thread_row(code)
            rows = ROWS[code[0]] or return
            send(rows).find { it["id"] == code }
        end

        def tree_list = @data.fetch("tree", [])
        def noticed_rows = @data.fetch("noticed_items", [])
        def tree_rows = tree_list.to_h { [it["id"], it] }
        def ask_rows = @data.fetch("asks", [])
        def goal_rows = @data.fetch("goals")
        def questions_all = @data["questions"] + @data["closed_questions"]

        def found((letter, row))
            refuse(409, "No such item in this ledger.") unless row
            return unless done?(letter, row)

            refuse(409, "#{row["id"]} is #{ended(letter, row)}: it takes " \
                        "no action.")
        end

        # Whether an item is done, dropped or given up.
        def done?(letter, row)
            case letter
            when "P" then row["settled"] || GONE.include?(row["status"])
            when "O" then @data["closed_questions"].include?(row)
            when "G" then row["done"]
            when "U" then row["state"] == "superseded"
            end
        end

        def ended(letter, row)
            case letter
            when "P" then row["status"]
            when "O" then "answered"
            when "G" then "done"
            else row["state"]
            end
        end
    end
end
