# frozen_string_literal: true

require "ledger/commands/action_take"
require "ledger/noticed_keep"

module Ledger
    module Commands
        # `--keep WHY` of `edit PATH Z<n>`: the user keeps a noticed line,
        # with their reason (NoticedKeep); `--take N<n>` takes the viewer's
        # `keep` entry whose text is that reason.
        module EditKeep
            OPTION = { keep: ["--keep WHY", "a noticed line: the user keeps " \
                                            "it, with their reason"] }.freeze

            private

            def keeping? = @opts.key?(:keep)

            # The entry the viewer sent for the reason given.
            def keeping(own)
                ActionTake::Acting.new(action: "keep", item: own,
                                       fields: { "text" => reason })
            end

            def reason = line(@opts[:keep], "--keep")

            def keep(change, id)
                NoticedKeep.call(change, id, reason) if keeping?
            end

            # Refused unless the line kept is a noticed line.
            def keep_flag!(id)
                return unless keeping? && !id.match?(self.class::Z)

                refuse("--keep is a noticed line's")
            end
        end
    end
end
