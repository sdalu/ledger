# frozen_string_literal: true

module Ledger
    module Commands
        # The rows a piece names beside its own: `--builds O<n>[,O<m>...]`,
        # the open questions it builds (one piece at most per question,
        # `none` clears them; the link is the question's `built_by_id`),
        # and `--status obsolete --obsoleted-by P<n>`, the piece that
        # replaces it. Resolved inside the write, so a refusal leaves
        # nothing written; any other status clears obsoleted_by.
        class PieceBuilds
            QUESTION = /\AO[1-9]\d*\z/
            PIECE = /\AP[1-9]\d*\z/
            # What a replacement may not be.
            ENDED = %w[obsolete dropped].freeze

            def initialize(change, db, old, opts)
                @change = change
                @db = db
                @old = old
                @opts = opts
            end

            # The columns the flags given set: obsoleted_by_id.
            def columns
                out = {}
                out[:obsoleted_by_id] = obsoleted_by if @opts.key?("status")
                out
            end

            # The questions PIECE (its row id) builds, once the flag names
            # them: the ones it built before and no longer names are
            # released.
            def write(piece)
                return unless @opts.key?("builds")

                named = builds(piece)
                ids = @db[:questions].where(built_by_id: piece).select_map(:id)
                (ids - named).each { builder(it, nil) }
                named.each { builder(it, piece) }
            end

            private

            def builder(question, piece)
                @change.update(:questions, question, built_by_id: piece)
            end

            # The row ids of the open questions the flag names.
            def builds(piece)
                value = @opts["builds"].strip
                return [] if value == "none"

                refs(value).map do |ref|
                    question = open_question(ref)
                    taken!(ref, question, piece)
                    question[:id]
                end
            end

            def refs(value)
                refs = value.split(/[,\s]+/).reject(&:empty?).uniq
                return refs if refs.any? && refs.all? { QUESTION.match?(it) }

                fail!("--builds takes O<n>[,O<n>...] or none, not #{value}")
            end

            def open_question(value)
                question = find(value, "Open")
                return question unless question[:closed_at]

                fail!("#{value} is answered: --builds names an open question")
            end

            # One piece builds a question: another one already doing so
            # is refused, not moved.
            def taken!(value, question, piece)
                other = question[:built_by_id]
                return if other.nil? || other == piece

                fail!("#{value} is built by " \
                      "P#{@db[:pieces].where(id: other).get(:n)}: one piece " \
                      "builds a question")
            end

            def obsoleted_by
                return unless @opts["status"].strip == "obsolete"

                if @old && @old[:status] == "out"
                    fail!("P#{@old[:n]} is out: a piece out is not made " \
                          "obsolete")
                end
                replacement[:id]
            end

            def replacement
                value = @opts["obsoleted-by"].strip
                fail!("--obsoleted-by takes P<n>, not #{value}") unless
                    PIECE.match?(value)
                piece = find(value, "Pieces")
                fail!("#{value} cannot replace itself") if piece[:id] ==
                                                           @old&.fetch(:id)
                return piece unless ENDED.include?(piece[:status])

                fail!("#{value} is #{piece[:status]}: it replaces nothing")
            end

            def find(ref, section)
                @change.resolve(ref).last
            rescue Unknown
                fail!("no #{ref} under #{section}")
            end

            def fail!(message) = raise(Refused, message)
        end
    end
end
