# frozen_string_literal: true

module Ledger
    module Commands
        # `noticed PATH TEXT`: a line under `Out of scope, noticed`; its
        # id, Z<n>, is the first line printed. `--until P<n>:commit|verified`
        # ends it when that event is recorded.
        class Noticed < CLI::Command
            USAGE = "PATH TEXT"
            OPTIONS = { until: Expiring::OPTION }.freeze
            SUMMARY = "a line under Out of scope, noticed"

            private

            def flags(parser) = dry_run(parser)

            def run(path, text)
                text = line(text, "the text")
                result = write(path, own: text) do |change|
                    columns = Expiry.columns(change, journal.db, @opts[:until])
                    "Z#{change.insert(:noticed, line: "- #{text}", **columns)}"
                end
                emit(result, path, first: result.value, lines: ["- #{text}"])
                0
            end
        end
    end
end
