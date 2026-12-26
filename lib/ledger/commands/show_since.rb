# frozen_string_literal: true

require "time"

require "ledger/ledger_seen"

module Ledger
    module Commands
        # `show PATH --json --since WHEN`: the time WHEN names, for the
        # `moved_since` the ledger's JSON then carries (MovedSince).
        module ShowSince
            SINCE = "with --json: what moved after WHEN, YYYY-MM-DD[ HH:MM], " \
                    "or `seen` for the last mark of the viewer"
            WHEN = /\A\d{4}-\d{2}-\d{2}(?:[ T]\d{2}:\d{2}(?::\d{2})?)?\z/

            # Adds --since to the command's flags; prepended, for the
            # command defines `flags` itself.
            module Flag
                private

                def flags(parser)
                    super
                    parser.on("--since WHEN", SINCE) { @opts[:since] = it }
                end
            end

            def self.included(base) = base.prepend(Flag)

            private

            # The flags that go with the whole ledger only: --all is for its
            # Markdown, --since for its JSON.
            def refuse_flags(ref)
                refuse("--all is for the whole ledger's Markdown") if
                    @opts[:all] && (ref || @opts[:json])
                refuse("--since is for the whole ledger's JSON") if
                    @opts[:since] && (ref || !@opts[:json])
            end

            # The ledger's JSON, with `moved_since` when --since names a
            # time.
            def ledger_json(id)
                since = since(id)
                Render::Json.generate(Read.ledger(journal, id, since:))
            end

            # The time (ms) --since names; nil without it.
            def since(id)
                word = @opts[:since] or return

                if word == "seen"
                    return LedgerSeen.at(journal.db, id) ||
                           refuse("the ledger was never marked seen")
                end
                refuse("--since takes #{SINCE}") unless WHEN.match?(word)
                (Time.parse(word).to_f * 1000).to_i
            end
        end
    end
end
