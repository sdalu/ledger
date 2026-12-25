# frozen_string_literal: true

require "ledger/tree"
require "ledger/tree_parent"
require "ledger/tree_trigger"

module Ledger
    # What a write of an item says of its place in the tree (Tree): the
    # `tree` row it keeps, its time last written, its next step and return
    # point, its parent. The caller holds the write (a Change).
    #
    #     TreeWrite.touch(change, :pieces, row_id)
    #     TreeWrite.new(change).apply("P7", parent: "G1", next_step: "x")
    #
    # A parent is a `parent` link edge; an ask's is the item it sits under
    # (`asks.under_kind`, `asks.under_id`), set when it is filed
    # (UserAsk), so an ask takes no `parent` here. A piece's trigger is
    # the text of one of Triggers' kinds, kept in its `tree` row.
    class TreeWrite
        include TreeParent
        include TreeTrigger

        # What `apply` did to REF's parent, to PARENT: EVENT is :opened (an
        # item that had none gained one), :re_parented (it changed or was
        # taken off) or nil (it stayed); ARMED the trigger text it gained,
        # nil when its trigger stayed or was taken off.
        Outcome = Data.define(:ref, :parent, :event, :armed)

        KINDS = Tree::TABLES.invert.freeze

        # Marks the item of TABLE and ROW_ID written by CHANGE: its `tree`
        # row made when it has none, its time set. A table that is no
        # item's marks the piece or question its ROW hangs from. DELETED:
        # the row is gone, so an item is not marked for its own deletion.
        def self.touch(change, table, row_id, row = nil, deleted: false)
            kind = KINDS[table]
            return if kind && deleted

            kind, row_id = owner(row) unless kind
            return unless kind

            change.touch(kind, row_id) { |id, at| mark(change, kind, id, at) }
        end

        # [letter, row id] of the piece or question a child row hangs from.
        def self.owner(row)
            return unless row
            return ["P", row[:piece_id]] if row[:piece_id]

            ["O", row[:question_id]] if row[:question_id]
        end

        # The `tree` row of item KIND and ID at time AT, written.
        def self.mark(change, kind, id, at)
            old = change.row(:tree, item_kind: kind, item_id: id)
            if old
                change.update(:tree, old[:id], touched_at: at) unless
                    old[:touched_at] == at
            else
                change.insert(:tree, item_kind: kind, item_id: id,
                                     touched_at: at)
            end
        end

        def initialize(change)
            @change = change
            @db = change.db
        end

        # Sets what is given of REF's tree fields: `next_step` and
        # `return_point` (a value of '' clears it), `parent` (a G<n>, P<n>
        # or O<n>, `none` to take it off) and `trigger` (a piece's, '' takes
        # it off); -> an Outcome.
        def apply(ref, parent: nil, next_step: nil, return_point: nil,
                  trigger: nil)
            kind, row = item(ref)
            if parent && kind == "U"
                raise Refused, "an ask sits under the item it is filed " \
                               "under: --under"
            end
            armed = fields(kind, row[:id], next_step:, return_point:, trigger:)
            self.class.touch(@change, Tree::TABLES.fetch(kind), row[:id])
            Outcome.new(ref:, parent:, armed:,
                        event: (reparent(kind, row, ref, parent) if parent))
        end

        private

        def item(ref)
            unless Tree::REF.match?(ref)
                raise Refused, "--parent, --next and --return are for goals, " \
                               "pieces, questions, asks and noticed lines, " \
                               "not #{ref}"
            end
            table, row = @change.resolve(ref)
            [KINDS.fetch(table), row]
        rescue Unknown
            raise Refused, "#{ref} is no item of this ledger"
        end

        # Sets the fields given of the item KIND, ID; -> the trigger text
        # it gained, else nil.
        def fields(kind, id, next_step:, return_point:, trigger:)
            given = { next_step:, return_point: }.compact
                                                 .transform_values { line(it) }
            given[:trigger] = trigger_text(kind, trigger) unless trigger.nil?
            return if given.empty?

            self.class.mark(@change, kind, id, @change.at)
            row = @change.row(:tree, item_kind: kind, item_id: id)
            @change.update(:tree, row[:id], **given)
            given[:trigger] unless given[:trigger] == row[:trigger]
        end

        # A line, or nil for the empty one, which clears the field.
        def line(value)
            value = value.to_s.strip
            if value.match?(/[\r\n]/)
                raise Refused, "a next step or a return point holds a line " \
                               "break"
            end

            value unless value.empty?
        end

        # The parent of the item ROW set to TEXT; -> the event it was.
        def reparent(kind, row, ref, text)
            was = @change.row(:links, kind: "parent", from_kind: kind,
                                      from_row: row[:id])
            return unset(was) if text == "none"

            letter, target = parent_row(text)
            return if was && was[:to_kind] == letter &&
                      was[:to_row] == target[:id]

            refuse_parent!(kind, ref, [letter, target], text)
            put(kind, row, was, [letter, target])
            was ? :re_parented : :opened
        end

        def put(kind, row, was, (letter, target))
            @change.delete(:links, was[:id]) if was
            @change.insert(:links, kind: "parent", from_kind: kind,
                                   from_row: row[:id], to_kind: letter,
                                   to_row: target[:id])
        end

        def unset(was)
            return unless was

            @change.delete(:links, was[:id])
            :re_parented
        end
    end
end
