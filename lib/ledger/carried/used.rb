# frozen_string_literal: true

require "ledger/carried"

module Ledger
    module Carried
        # A carried word is newer than what the pieces await and is
        # consumed once for each piece: a message already in an outcome
        # `words.carried` or a decision of a piece is refused for that
        # piece. A series' decision at its piece's await carries the
        # message in its quote, so it is found the same way.
        module Used
            module_function

            def check!(db, target, at, message)
                refs = target.refs.join(", ")
                unless at > target.since
                    Carried.refuse(:newer, "the word is not newer than the " \
                                           "await of #{refs}")
                end
                used = target.refs & filed(db, target, message)
                return if used.empty?

                Carried.refuse(:reused, "#{message} was already consumed " \
                                        "for #{used.join(", ")}")
            end

            # The refs of TARGET that MESSAGE was filed for.
            def filed(db, target, message)
                like = "%message #{db.dataset.escape_like(message)},%"
                outcomes(db, target, like) + decided(db, target, like)
            end

            def outcomes(db, target, like)
                db[:outcomes].where(ledger_id: target.ledger_id,
                                    rule: "words.carried", ref: target.refs)
                             .where(Sequel.like(:detail, like, escape: "\\"))
                             .select_map(:ref)
            end

            def decided(db, target, like)
                db[:decisions].where(ledger_id: target.ledger_id)
                              .where(Sequel.like(:body, like, escape: "\\"))
                              .select_map(:body)
                              .filter_map { it[/\AP[1-9]\d*(?=:)/] }
            end
        end
    end
end
