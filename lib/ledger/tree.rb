# frozen_string_literal: true

require "ledger/asks"

module Ledger
    # The ledger as a tree (docs/journal.md, section 1): the fields a
    # thread of the work carries, as the tables hold them, read from a
    # Snapshot. An item (a goal G, piece P, question O, ask U or noticed
    # line Z) has a `tree` row once it is written: its next step, its
    # return point and the time it was last written; its parent is a
    # `parent` link edge, an ask's the item it sits under. An id is the
    # visible one, a noticed line's the id of its row.
    #
    #     Tree.read(snapshot)["P7"]   # => Entry(parent: "G1", ...)
    #     Tree.children(snapshot, "G1")   # => ["P7", "O2"]
    module Tree
        # Item letter => the table of its rows.
        TABLES = { "G" => :goals, "P" => :pieces, "O" => :questions,
                   "U" => :asks, "Z" => :noticed }.freeze
        # The letters an item can sit under.
        PARENTS = %w[G P O].freeze
        REF = /\A(?<kind>[GPOUZ])(?<n>[1-9]\d*)\z/
        # What a piece's status says of an item that is given up: a parent
        # no child is opened under.
        GONE = %w[dropped obsolete].freeze
        # What an item says of itself when it carries no next step of its
        # own: a piece's doing line, else its plan.
        OWN_STEP = %i[doing plan].freeze

        # One item: `parent` the id above it (nil for none), `next_step`
        # and `return_point` its words (nil for none), `touched_at` ms.
        Entry = Data.define(:id, :parent, :next_step, :return_point,
                            :touched_at)

        module_function

        # The visible id of ROW of the item letter KIND.
        def id(kind, row) = "#{kind}#{kind == "Z" ? row[:id] : row[:n]}"

        # {id => Entry} of every item with a `tree` row, in row order.
        def read(snapshot)
            ids = ids(snapshot)
            parents = parents(snapshot, ids)
            snapshot.tree.to_h do |row|
                id = ids.fetch([row[:item_kind], row[:item_id]])
                [id, Entry.new(id:, parent: parents[id],
                               next_step: row[:next_step],
                               return_point: row[:return_point],
                               touched_at: row[:touched_at])]
            end
        end

        # {[letter, row id] => the visible id} of every item.
        def ids(snapshot)
            TABLES.each_with_object({}) do |(kind, table), out|
                snapshot[table].each { out[[kind, it[:id]]] = id(kind, it) }
            end
        end

        # {id => the id of its parent}: the parent edges, and the item
        # each ask sits under.
        def parents(snapshot, ids)
            edges = snapshot.links.select { it[:kind] == "parent" }
            from = edges.to_h do |edge|
                [ids.fetch([edge[:from_kind], edge[:from_row]]),
                 ids.fetch([edge[:to_kind], edge[:to_row]])]
            end
            snapshot.asks.each do |ask|
                under = Asks.under_ref(snapshot, ask)
                from[Asks.id(ask)] = under if under
            end
            from
        end

        # The ids of the items directly under ID, in the order of the
        # tables.
        def children(snapshot, id)
            read(snapshot).values.select { it.parent == id }.map(&:id)
        end

        # The items under ID, each with those under it: [{id, title,
        # children}], in the order they were first written.
        def below(snapshot, id, entries = read(snapshot),
                  titles = titles(snapshot))
            entries.values.select { it.parent == id }.map do |entry|
                { id: entry.id, title: titles[entry.id],
                  children: below(snapshot, entry.id, entries, titles) }
            end
        end

        # {id => the words that name the item}.
        def titles(snapshot)
            TABLES.each_with_object({}) do |(kind, table), out|
                snapshot[table].each { out[id(kind, it)] = title(it) }
            end
        end

        # A goal's title or its short line or its quote; a noticed line
        # without its dash; else the item's title.
        def title(row)
            return row[:line].delete_prefix("- ") if row.key?(:line)

            [row[:title], row[:short], row[:quote]].find { !it.to_s.empty? }
        end

        # What ID does next: its own next step, else a piece's doing line
        # or plan; nil when it has none. SNAPSHOT is the ledger as written.
        def next_step(snapshot, id)
            read(snapshot)[id]&.next_step || piece_step(snapshot, id)
        end

        # A piece's doing line, else its plan; nil for another item.
        def piece_step(snapshot, id)
            match = REF.match(id)
            return unless match && match[:kind] == "P"

            row = snapshot.pieces.find { it[:n] == match[:n].to_i }
            OWN_STEP.filter_map { row[it]&.strip }.find { !it.empty? }
        end

        # The ids from ID up to its root, ID first.
        def above(entries, id)
            chain = [id]
            while (up = entries[chain.last]&.parent) && !chain.include?(up)
                chain << up
            end
            chain
        end
    end
end
