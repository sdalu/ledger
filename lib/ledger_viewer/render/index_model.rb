# frozen_string_literal: true

require "json"

module LedgerViewer
    module Render
        # The index's model, GET /model: the Node (IndexNode) of each live
        # ledger as plain JSON, `ledgers` in the index's order and `rev`
        # the stamp of all of them. A time is milliseconds since the epoch;
        # nothing in it is an age, which the reader works out from its
        # own clock.
        module IndexModel
            module_function

            # The JSON of NODES, which STAMP (Stamp.of) names.
            def json(nodes, stamp)
                JSON.generate({ rev: stamp, ledgers: nodes.map { plain(it) } })
            end

            # VALUE as what JSON says: records become objects, keys and
            # symbols strings.
            def plain(value)
                case value
                when Data, Struct then plain(value.to_h)
                when Hash then value.to_h { |key, one| [key.to_s, plain(one)] }
                when Array then value.map { plain(it) }
                when Time then (value.to_f * 1000).to_i
                when Symbol then value.to_s
                else value
                end
            end
        end
    end
end
