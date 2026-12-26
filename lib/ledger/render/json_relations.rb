# frozen_string_literal: true

module Ledger
    module Render
        class Json
            # The ledger's place among the others (Relations): `parent`, a
            # link or null, `related` and `children`, lists of links. A link
            # is `{id, address, closed, goal, goal_title, goal_done}`: the
            # other ledger, and the goal of the parent the link names (null
            # for none; on a child, the goal of this ledger it serves).
            def self.relations(view)
                { parent: view.parent&.to_h,
                  related: view.related.map(&:to_h),
                  children: view.children.map(&:to_h) }
            end
        end
    end
end
