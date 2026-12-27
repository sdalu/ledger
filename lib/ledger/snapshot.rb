# frozen_string_literal: true

require "ledger/expiry"
require "ledger/stamps"

module Ledger
    # One ledger's rows as plain Ruby values: the ledger row and, per
    # table, its rows as hashes in id order. The shape every reader uses,
    # and the before and after of a write. Pictures come without their
    # bytes, which stay in the journal. Its Stamps, when the events
    # last wrote what a picture shows, ride along outside the rows: two
    # snapshots are equal by their rows alone.
    class Snapshot
        # Keyed by ledger_id.
        LEDGER_TABLES = %i[goals criteria constraints facts decisions links
                           pieces piece_returns piece_assessments
                           questions noticed asks series_words
                           inbox_entries tree ledger_relations grants].freeze
        # Keyed by piece_id, through pieces.
        PIECE_TABLES = %i[piece_links piece_awaits piece_scopes
                          piece_briefs piece_criteria piece_pictures
                          piece_commits piece_gates piece_reports
                          piece_diffs].freeze
        # Keyed by question_id, through questions.
        QUESTION_TABLES = %i[question_choices question_items question_sees
                             question_pictures].freeze
        # The child tables, by the key naming their owner and its table.
        CHILDREN = { piece_id: [:pieces, PIECE_TABLES],
                     question_id: [:questions, QUESTION_TABLES] }.freeze
        PICTURE_COLUMNS = %i[id ledger_id name path type event_id].freeze
        TABLES = (LEDGER_TABLES + PIECE_TABLES + QUESTION_TABLES +
                  [:pictures]).freeze

        # ONLY names the tables a reader needs when it needs few (the
        # others are not read, and asking a snapshot for one raises).
        def self.read(db, ledger_id, only: TABLES)
            ledger = db[:ledgers].where(id: ledger_id).first
            raise Unknown, "no ledger L#{ledger_id}" unless ledger
            tables = only.to_h { [it, rows(db, it, ledger_id)] }
            stamps = Stamps.read(db, ledger_id) if only.include?(:pictures)
            new(ledger, tables, stamps: stamps || Stamps::NONE)
        end

        def self.rows(db, table, ledger_id)
            set = db[table].order(:id)
            set = set.select(*PICTURE_COLUMNS) if table == :pictures
            set.where(owner(db, table, ledger_id)).all.each(&:freeze).freeze
        end

        # The condition that picks a table's rows of one ledger.
        def self.owner(db, table, ledger_id)
            key, (parent,) = CHILDREN.find do |_, (_, tables)|
                tables.include?(table)
            end
            return { ledger_id: } unless key

            { key => db[parent].where(ledger_id:).select(:id) }
        end

        attr_reader :ledger, :tables, :stamps

        def initialize(ledger, tables, stamps: Stamps::NONE)
            @ledger = ledger.freeze
            @tables = tables.freeze
            @stamps = stamps
            freeze
        end

        def ledger_id = ledger[:id]
        def [](table) = tables.fetch(table)
        def ==(other) = other.is_a?(Snapshot) && to_h == other.to_h
        alias eql? ==
        def hash = to_h.hash
        def to_h = { ledger:, tables: }

        TABLES.each { |table| define_method(table) { tables.fetch(table) } }

        # The facts and noticed lines neither done nor retired
        # (Expiry): the ones every live list shows.
        def live_facts = facts.select { Expiry.live?(it) }
        def live_noticed = noticed.select { Expiry.live?(it) }
    end
end
