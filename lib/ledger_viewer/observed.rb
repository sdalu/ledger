# frozen_string_literal: true

require "ledger/delegates"
require "ledger/render/json"

module LedgerViewer
    # What the hooks saw the delegates do (Ledger::Delegates), as the
    # viewer reads it: each piece's `seen` in a ledger's document, and the
    # version of a ledger's entry, which moves with a call, a gate and the
    # quiet limit so that a page watching it draws them as they come.
    module Observed
        module_function

        # {[address, "P<n>"] => Ledger::Delegates::Seen}.
        def read(journal_path) = Ledger::Delegates.read(journal_path)

        # The document with each piece told what its delegate was seen to
        # do (`seen`): the times of its first and last call, the tool, the
        # gate command running, and `quiet`, the minutes of silence once
        # they pass the limit; absent for a piece no delegate was seen on.
        def document(document, journal_path, address, now: now_ms)
            seen = read(journal_path)
            document["pieces"].each do |piece|
                one = seen[[address, piece["id"]]] or next
                piece["seen"] = hash(one, now)
            end
            document
        end

        # The entry's version: its last event, and the mark of what was
        # seen on its pieces.
        def version(event, address, seen, now: now_ms)
            mark = Ledger::Delegates.mark(seen, address, now,
                                          quiet: Ledger::Delegates::QUIET)
            mark.empty? ? event : "#{event}#{mark}"
        end

        def hash(one, now)
            last = one.last_call_at || one.first_call_at
            quiet = Ledger::Delegates.quiet?(one, now,
                                             quiet: Ledger::Delegates::QUIET)
            { "first_call_at" => time(one.first_call_at),
              "last_call_at" => time(one.last_call_at),
              "last_tool" => one.last_tool, "gate" => one.gate,
              "quiet" => (((now - last) / 60_000) if quiet) }
        end

        def time(millis) = Ledger::Render::Json.time(millis)

        def now_ms = (Time.now.to_f * 1000).to_i
    end
end
