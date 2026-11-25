# frozen_string_literal: true

module Ledger
    module Commands
        # `--until EVENT` on the words that write a fact or a noticed
        # line (Expiry): the option, and the columns it sets on a row.
        module Expiring
            OPTION = ["--until EVENT",
                      "a fact or noticed line: P<n>:commit or " \
                      "P<n>:verified, when it is done; empty clears it"].freeze

            private

            # Sets the expiry --until gave on the row ROW of TABLE; nothing
            # when it was not given.
            def expiring(change, table, row)
                return unless @opts.key?(:until)

                columns = Expiry.columns(change, journal.db, @opts[:until])
                change.update(table, row, **columns)
            end
        end
    end
end
