# frozen_string_literal: true

require "ledger/relations"

module Ledger
    module Commands
        # What `show PATH` says of a ledger's place among the others
        # (Relations): a block after the Markdown's header line, the lines
        # `under` prints; nothing for a ledger with no parent and no
        # related ledger.
        module ShowRelations
            # Heads the Markdown; prepended, for the command defines
            # `markdown` itself.
            module Headed
                private

                def markdown(snapshot)
                    view = Relations.read(journal.db, snapshot)
                    text = super
                    return text if view.parent.nil? && view.related.empty?

                    header, rest = text.split("\n\n", 2)
                    [header, Relations.lines(view).join("\n"), rest]
                        .join("\n\n")
                end
            end

            def self.included(base) = base.prepend(Headed)
        end
    end
end
