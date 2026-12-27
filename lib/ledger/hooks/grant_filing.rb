# frozen_string_literal: true

require "stringio"

require "ledger/cli"

module Ledger
    module Hooks
        # The filing of one use of the standing grant (GrantUse), by
        # `allow --used` through bin/ledger's own command: the record hook
        # files a commit's once it has landed (CommitRecord) and a push's
        # or a merge's once the command went through (GrantRecord).
        module GrantFiling
            module_function

            # Files one use: -> why it could not be, nil when it was.
            def one(address, action, pieces, refs)
                argv = ["allow", address, "--used", action,
                        "--refs", refs.join(",")]
                argv += ["--pieces", pieces.join(",")] unless pieces.empty?
                err = StringIO.new
                return if CLI.run(argv, out: StringIO.new, err:).zero?

                "the use of the standing grant could not be filed: " \
                    "#{err.string.strip}"
            end
        end
    end
end
