# frozen_string_literal: true

require "ledger/commands/prepares"

module Ledger
    module Commands
        # The `--by` link of a question: the piece named, resolved for a
        # new question, and `ask PATH O<n> --by P<n>|none [--no-picture
        # WHY]`, which sets, changes or clears it on an open one, and in
        # the same call says why it needs no picture.
        class AskBy
            # The question text `ask` reads as an existing question.
            QUESTION = /\AO[1-9]\d*\z/
            NO_WHY = "--no-picture says why the question needs no picture"

            def self.question?(text) = QUESTION.match?(text.strip)

            # The row id of the piece REF names, which must not be dropped.
            def self.piece(change, ref)
                raise Refused, "--by names a piece, P<n>" unless
                    ref.match?(/\AP[1-9]\d*\z/)

                row = change.resolve(ref).last
                if row[:status] == "dropped"
                    raise Refused, "--by #{ref}: that piece is dropped and " \
                                   "will prepare nothing"
                end
                row[:id]
            end

            def initialize(change, db, opts)
                @change = change
                @db = db
                @opts = opts
            end

            # -> the question's visible id once its link is written.
            def relink(ref)
                value = @opts["by"]&.strip or
                    refuse("#{ref} is changed by --by P<n> or --by none")
                flags(ref)
                row = open_question(ref)
                by_id = value == "none" ? nil : self.class.piece(@change, value)
                Prepares.by!(@change, @db, by_id, ref) if by_id
                @change.own = ref
                @change.update(:questions, row[:id], by_id:, **no_picture(row))
                ref
            end

            private

            def flags(ref)
                other = @opts.keys.grep(String) - %w[by no-picture]
                return if other.empty?

                refuse("#{ref} takes only --by and --no-picture, not " \
                       "--#{other.first}")
            end

            # The `no_picture` column the flag sets, a why; the pictures a
            # piece still owes the question go, a picture placed in the
            # journal is refused.
            def no_picture(row)
                why = @opts["no-picture"]&.strip or return {}
                refuse(NO_WHY) if why.empty?
                drop_pending(row)
                { no_picture: why }
            end

            # The pictures a piece owes the question; one placed in the
            # journal is refused.
            def drop_pending(row)
                pictures = @db[:question_pictures].where(question_id: row[:id])
                if pictures.exclude(name: nil).any?
                    refuse("#{@change.own} shows a picture placed in the " \
                           "journal: --no-picture is for one without")
                end
                pictures.select_map(:id).each do |id|
                    @change.delete(:question_pictures, id)
                end
            end

            def refuse(message) = raise(Refused, message)

            def open_question(ref)
                row = @change.resolve(ref).last
                refuse("#{ref} is not asked under Open") if row[:closed_at]
                row
            end
        end
    end
end
