# frozen_string_literal: true

require "ledger/text/picker"

module Ledger
    module Commands
        # `ask PATH O<n> --recommend "LABEL, why" --reason TEXT`: the
        # recommendation of an open question changed, the one it replaces
        # and the reason kept on the question, in one event.
        class AskRecommend
            def initialize(change, db, opts)
                @change = change
                @db = db
                @opts = opts
            end

            # -> the question's visible id once its recommendation is
            # written.
            def call(ref)
                flags(ref)
                row = open_question(ref)
                rec, reason = texts(ref)
                check(ref, row, rec)
                @change.own = ref
                columns = { recommend: rec, recommend_was: row[:recommend],
                            recommend_reason: reason }
                @change.update(:questions, row[:id], **columns)
                ref
            end

            private

            def refuse(message) = raise(Refused, message)

            def flags(ref)
                if @opts.key?("by")
                    refuse("#{ref}: --by and --recommend are two changes; " \
                           "make them in two calls")
                end
                other = @opts.keys.grep(String) - %w[recommend reason]
                return if other.empty?

                refuse("#{ref} takes only --recommend and --reason, not " \
                       "--#{other.first}")
            end

            # [the new recommendation, the reason], both required.
            def texts(ref)
                [text("recommend", "#{ref}: --recommend gives the new " \
                                   "recommendation, `LABEL, why`"),
                 text("reason", "#{ref}: a changed recommendation needs " \
                                "--reason, why it moved")]
            end

            def text(name, message)
                value = @opts[name]&.strip
                refuse(message) if value.to_s.empty?
                value
            end

            def open_question(ref)
                row = @change.resolve(ref).last
                if row[:closed_at]
                    refuse("#{ref} is not asked under Open: answered or " \
                           "closed, its recommendation stays")
                end
                row
            end

            # REC must name one of the question's choices, as at filing.
            def check(ref, row, rec)
                opts = choices(row)
                refuse("#{ref} has no choices to recommend among") if
                    opts.empty?
                why = Text::Recommend.problem(rec, opts, items(row))
                refuse("#{ref}: #{why} (G5)") if why
                return unless rec == row[:recommend]

                refuse("#{ref} already recommends that")
            end

            def choices(row)
                @db[:question_choices].where(question_id: row[:id])
                                      .order(:position).all.map do |choice|
                    words = choice[:label]
                    words += " = #{choice[:effect]}" if choice[:effect]
                    words += "; #{choice[:cost]}" if choice[:cost]
                    words
                end
            end

            def items(row)
                @db[:question_items].where(question_id: row[:id])
                                    .order(:position).select_map(:text)
            end
        end
    end
end
