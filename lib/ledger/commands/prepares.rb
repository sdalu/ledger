# frozen_string_literal: true

require "ledger/hold"

module Ledger
    module Commands
        # The refusals that keep a piece from waiting on a question it
        # prepares: the question waits on the piece (`ask --by`, a pending
        # picture) and the piece, held on the question, on the user's
        # answer, which the user is never shown. Such a piece builds the
        # question instead.
        module Prepares
            INSTEAD = "have %s build it instead: `ledger piece PATH %s " \
                      "--builds %s`, then `ledger ask PATH %s --by none`"

            module_function

            # `--by` of question REF (O<n>, possibly not written yet) to
            # the piece row PIECE_ID: refused when the piece's hold names it.
            def by!(change, db, piece_id, ref)
                piece = db[:pieces].where(id: piece_id).first
                why = held_on(change, db, piece)
                return unless why && Hold.asked(why).include?(ref[1..].to_i)

                at = "P#{piece[:n]}"
                raise Refused, "--by #{at}: #{at} is held on #{ref} " \
                               "(\"#{why}\"), it would wait on the question " \
                               "it prepares; #{format(INSTEAD, at, at, ref,
                                                      ref)}"
            end

            # The reason the hold on PIECE (a row) is still in force.
            def held_on(change, db, piece)
                pieces = db[:pieces].where(ledger_id: change.ledger_id).all
                owing = Hold.owing(db[:piece_awaits].all,
                                   db[:piece_commits].all)
                Hold.active(piece, pieces, owing)
            end

            # `--hold` TEXT on the piece row PIECE_ID: refused when it
            # names an open question the piece prepares.
            def hold!(change, db, piece_id, text)
                open = db[:questions].where(ledger_id: change.ledger_id,
                                            closed_at: nil)
                Hold.asked(text).each do |n|
                    question = open.where(n:).first or next
                    next unless prepares?(db, piece_id, question)

                    at = "P#{db[:pieces].where(id: piece_id).get(:n)}"
                    raise Refused, held(at, "O#{n}")
                end
            end

            def held(at, ref)
                "--hold names #{ref}, which #{at} prepares (ask --by or a " \
                    "pending picture): it would wait on its own question; " \
                    "#{format(INSTEAD, at, at, ref, ref)}"
            end

            def prepares?(db, piece_id, question)
                question[:by_id] == piece_id ||
                    db[:question_pictures].where(question_id: question[:id],
                                                 pending_id: piece_id).any?
            end
        end
    end
end
