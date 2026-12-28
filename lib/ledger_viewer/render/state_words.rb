# frozen_string_literal: true

module LedgerViewer
    module Render
        # The state word of each item of a ThreadsTree, by id: what an item
        # code is coloured by, wherever it is drawn.
        module StateWords
            module_function

            def of(tree) = tree.nodes.to_h { [it.id, it.word] }
        end
    end
end
