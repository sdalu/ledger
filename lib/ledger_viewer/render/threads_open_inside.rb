# frozen_string_literal: true

module LedgerViewer
    module Render
        # How many threads under a done one are still live or waiting: a
        # thread that says it is done while work goes on inside it keeps
        # its state and carries the count (Node#open_inside).
        module ThreadsOpenInside
            OPEN = %i[live waiting].freeze

            module_function

            # `nodes` (children filled in) with `open_inside` set on every
            # done one.
            def fill(nodes)
                index = nodes.to_h { [it.id, it] }
                nodes.map do |node|
                    next node unless node.state == :done

                    open = under(index, node).count { OPEN.include?(it.state) }
                    node.with(open_inside: open)
                end
            end

            # Every node below `node`.
            def under(index, node)
                node.children.flat_map do |id|
                    [index.fetch(id), *under(index, index.fetch(id))]
                end
            end
        end
    end
end
