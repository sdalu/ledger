# frozen_string_literal: true

module Ledger
    # How a ledger sits to the others (docs/journal.md, section 1,
    # `ledger_relations`): the parent it is a subproject of, the ledgers
    # related to it, the ledgers under it. Derived at each read from the
    # journal's rows, so a closed parent shows as closed at once.
    #
    #     Relations.read(db, snapshot).parent&.address
    #     Relations.resolve(db, "L3")        # the ledger row, live or closed
    module Relations
        # One ledger on the other end of a link: its `id`, `address`,
        # whether it is `closed`, and, for a parent link or a child, the
        # goal the link names (`goal` "G2" or nil, its title, whether it
        # is done).
        Link = Data.define(:id, :address, :closed, :goal, :goal_title,
                           :goal_done)

        # `parent` a Link or nil, `related` and `children` lists of Links.
        View = Data.define(:parent, :related, :children) do
            def none? = parent.nil? && related.empty? && children.empty?
        end

        NONE = View.new(parent: nil, related: [].freeze,
                        children: [].freeze).freeze
        # A ledger by its id.
        BY_ID = /\AL([1-9]\d*)\z/
        # A parent: a ledger (address or L<id>), then optionally a goal.
        PARENT = /\A(?<ledger>.+?)(?::G(?<goal>[1-9]\d*))?\z/

        module_function

        # The View of SNAPSHOT's ledger in DB.
        def read(db, snapshot)
            id = snapshot.ledger_id
            own = snapshot.ledger_relations
            parent = own.find { it[:kind] == "parent" }
            View.new(parent: (link(db, other(db, parent), parent) if parent),
                     related: related(db, id, own),
                     children: children(db, id))
        end

        # The ledger row TEXT names, an `L<id>` (live or closed) or the
        # address of a live ledger; Unknown when there is none.
        def resolve(db, text)
            match = BY_ID.match(text)
            if match
                return db[:ledgers].where(id: match[1].to_i).first ||
                       raise(Unknown, "no ledger #{text}")
            end

            address = Address.parse(text)
            db[:ledgers].where(place: address.place, name: address.name,
                               closed_at: nil).first ||
                raise(Unknown, "no live ledger at #{address}")
        end

        # [the ledger part, the goal number or nil] of the parent TEXT
        # (`LEDGER` or `LEDGER:G<n>`).
        def split(text)
            match = PARENT.match(text.to_s)
            [match[:ledger], match[:goal]&.to_i]
        end

        # The ancestors of ledger ID, nearest first.
        def above(db, id)
            seen = []
            while (up = parent_id(db, id)) && !seen.include?(up)
                seen << up
                id = up
            end
            seen
        end

        def parent_id(db, id)
            db[:ledger_relations].where(ledger_id: id, kind: "parent")
                                 .get(:other_id)
        end

        # The words `under` and `show` say of VIEW: the parent, then the
        # related ledgers; none when it has neither.
        def lines(view)
            out = []
            out << "under: #{describe(view.parent)}" if view.parent
            unless view.related.empty?
                names = view.related.map { describe(it) }.join(", ")
                out << "related: #{names}"
            end
            out.empty? ? ["not under or related to any ledger"] : out
        end

        # `L3 /work/x/LEDGER.md G2 "Title" (closed)` for LINK.
        def describe(link)
            words = ["L#{link.id}", link.address]
            words << "#{link.goal} #{link.goal_title.inspect}" if link.goal
            words << "(closed)" if link.closed
            words.join(" ")
        end

        def address(row) = Address.of(row).to_s

        def other(db, relation)
            db[:ledgers].where(id: relation[:other_id]).first
        end

        def related(db, id, own)
            mine = own.select { it[:kind] == "related" }.map { it[:other_id] }
            theirs = db[:ledger_relations].where(kind: "related", other_id: id)
                                          .select_map(:ledger_id)
            ledgers = db[:ledgers].where(id: (mine + theirs).uniq).order(:id)
            ledgers.map { link(db, it) }
        end

        def children(db, id)
            rows = db[:ledger_relations].where(kind: "parent", other_id: id)
                                        .order(:ledger_id).all
            rows.map do |row|
                link(db, db[:ledgers].where(id: row[:ledger_id]).first, row)
            end
        end

        # The Link to the ledger row OTHER, with the goal RELATION names.
        def link(db, other, relation = nil)
            goal = db[:goals].where(id: relation[:goal_id]).first if
                relation && relation[:goal_id]
            Link.new(id: other[:id], address: address(other),
                     closed: !other[:closed_at].nil?,
                     goal: goal && "G#{goal[:n]}",
                     goal_title: goal&.[](:title),
                     goal_done: (!goal[:done_at].nil? if goal))
        end
    end
end
