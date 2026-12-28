# frozen_string_literal: true

require_relative "clock"
require_relative "helpers"
require_relative "index_figures"
require_relative "index_goals"
require_relative "index_waits"
require_relative "reading"
require_relative "state_words"
require_relative "text"
require_relative "threads_tree"

module LedgerViewer
    module Render
        # One live ledger as the index knows it: what the page reads of
        # it, from its Reading, the facts of its journal and what moved
        # in it since it was marked seen.
        #
        # name, place, file: what a row calls it and where it lives;
        # root, more: the title of its first live goal and how many
        # other goals are live; goals: the live goals (IndexGoals::Goal);
        # figures: its own (Figures); waits: IndexWaits; step: the next
        # step, {id:, text:, stored:} or nil; pin: the item the session
        # wrote last, {id:, title:, at:, attach:} or nil; moved: what moved
        # since the mark (MovedLately) or nil when never marked; up, related:
        # the links the ledger holds (`ledger` of its document); states:
        # {id => state} of each item of its tree, which colours its code.
        Node = Data.define(:lid, :ledger_id, :name, :place, :file, :updated,
                           :root, :more, :goals, :not_placed, :figures,
                           :waits, :step, :pin, :moved, :up, :related,
                           :states)

        # The input of the index for one ledger: its Ledgers::Entry, its
        # Reading, the `ledger` header of its document (which holds its
        # links to the other ledgers), the Facts of its journal and its
        # MovedLately (or nil).
        Source = Data.define(:entry, :reading, :links, :facts, :moved)

        # Builds the Node of a Source.
        class IndexNode
            # What the next step says when the ledger holds none: the
            # first piece a reader would take, by status.
            DERIVED = [["back", "read what %s brought back"],
                       ["out", "wait for %s, with the session"],
                       ["planned", "start %s"]].freeze
            SETTLED = %w[verified kept dropped obsolete].freeze

            def initialize(source)
                @entry = source.entry
                @reading = source.reading
                @header = source.links
                @facts = source.facts
                @moved = source.moved
                @tree = ThreadsTree.new(@reading, @facts)
            end

            def node
                waits = IndexWaits.new(@reading, @tree)
                goals = IndexGoals.new(@reading, waits)
                root, more = goals.root
                Node.new(**names, **standing(waits, goals), **links,
                         root:, more:, goals: goals.live, step:, pin:,
                         moved: @moved, states:)
            end

            private

            def states = StateWords.of(@tree)

            def names
                path = @entry.path
                { lid: @entry.id, ledger_id: @entry.ledger_id,
                  name: Helpers.project_name(@entry.project, path),
                  place: Clock.short(File.dirname(path)),
                  file: File.basename(path), updated: @reading.updated }
            end

            def standing(waits, goals)
                { not_placed: goals.not_placed, waits:,
                  figures: IndexFigures.new(@reading, waits).figures }
            end

            def links
                { up: @header["parent"], related: @header["related"] }
            end

            # The item the session wrote last, with the time it did.
            def pin
                node = @tree.here or return
                at = @facts.times.fetch(node.id).last
                { id: node.id, title: node.title, at:, state: node.state.to_s,
                  attach: @reading.attachments_of(node.id) }
            end

            # The step the ledger holds on a piece still to do, the
            # latest written; else the one a reader would take.
            def step = stored || derived

            def stored
                piece = held.max_by { @tree[it["id"]]&.touched.to_f } or return
                text = @reading.tree.dig(piece["id"], "next_step")
                { id: piece["id"], text: Text.shorten(text, 120),
                  stored: true }
            end

            def held
                open_pieces.select { @reading.tree.dig(it["id"], "next_step") }
            end

            def derived
                DERIVED.each do |status, words|
                    piece = open_pieces.find { it["status"] == status } or next
                    return derived_step(piece, format(words, piece["id"]))
                end
                nil
            end

            def derived_step(piece, words)
                title = Text.shorten(piece["title"], 70)
                { id: piece["id"], stored: false, text: "#{words}: #{title}" }
            end

            def open_pieces
                @reading.pieces.reject { SETTLED.include?(it["status"]) }
            end
        end
    end
end
