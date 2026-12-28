# frozen_string_literal: true

module LedgerViewer
    module Render
        # What a piece is tied to, as one line under its head: the pieces
        # it waits for (each with its state, the line opening with
        # 'ready —' on a planned piece whose waits are all settled), those
        # that wait on it, those it obsoletes, its successor and the
        # questions it builds, each part left out when empty and each item
        # a code of the item.
        class Ties
            def initialize(scope, reading)
                @scope = scope
                @reading = reading
            end

            def piece(piece)
                id = piece["id"]
                parts = [["waits for", chips(piece["after"])],
                         ["needed by", chips(naming(id, "after"))],
                         ["obsoletes", chips(naming(id, "obsoleted_by"))],
                         ["obsoleted by", successor(piece)],
                         ["builds", built(piece)]]
                line(parts.reject { it.last.empty? }, ready?(piece))
            end

            # The codes of the questions PIECE builds, "" when none; an
            # answered one is an item of the tree still.
            def built(piece) = chips(piece["builds"].map { it["question"] })

            # The code of a piece's successor, "" when it has none.
            def successor(piece) = chips([piece["obsoleted_by"]].compact)

            private

            # A planned piece all of whose waits are settled.
            def ready?(piece)
                after = piece["after"]
                piece["status"] == "planned" && after.any? &&
                    after.all? { settled?(it) }
            end

            def settled?(id) = find(id)&.fetch("settled", false)

            def find(id) = pieces_by_id[id]

            def pieces_by_id
                @pieces_by_id ||= @reading.pieces.to_h { [it["id"], it] }
            end

            # The ids of the pieces whose FIELD (an id or a list of ids)
            # names ID.
            def naming(id, field)
                @named ||= {}
                @named[field] ||= named_by(field)
                @named[field].fetch(id, [])
            end

            # {id => the ids of the pieces whose FIELD names it}, in the
            # order of the pieces.
            def named_by(field)
                named = {}
                @reading.pieces.each do |other|
                    Array(other[field]).uniq.each do |id|
                        (named[id] ||= []) << other["id"]
                    end
                end
                named
            end

            def line(parts, ready)
                return "" if parts.empty?

                lead = ready ? %(<span class="tie-ready">ready —</span>) : ""
                said = parts.map do |label, html|
                    %(<span class="tie"><span class="tie-label">#{label}) +
                        "</span> #{html}</span>"
                end
                %(<p class="ties">#{lead}#{said.join}</p>)
            end

            def chips(ids) = ids.map { @scope.code(it) }.join(" ")
        end
    end
end
