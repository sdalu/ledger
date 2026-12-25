# frozen_string_literal: true

require "json"

require "ledger/thread_match"
require "ledger/threads_events"

module Ledger
    module Commands
        # `match PATH [TEXT...] [--json]`: whether a message typed in the
        # session at PATH looks like a thread of another place. TEXT is
        # the message (its words joined, or standard input when none is
        # given); it is scored against the live items of every live ledger
        # (ThreadMatch), and one line `this looks like PLACE's thread CODE
        # (TITLE)` is printed only when another place's thread clearly
        # beats the best in PATH's own place; nothing otherwise. A line
        # printed is recorded as a `threads.wrong-session-matched` outcome
        # of PATH's ledger (the place and the thread, never the text). No
        # ledger is written.
        class Match < CLI::Command
            USAGE = "PATH [TEXT...]"
            SUMMARY = "read-only: name the thread of another place that " \
                      "TEXT (else standard input) looks like, when it " \
                      "beats PATH's own place; prints nothing otherwise"

            private

            def flags(parser)
                parser.on("--json", "JSON v1") { @opts[:json] = true }
            end

            def run(path, *words)
                place = Address.parse(path).place
                id = journal.ledger(path)[:id]
                text = words.empty? ? $stdin.read.to_s : words.join(" ")
                found = ThreadMatch.new(journal.db).call(place, text)
                record(found, place, id)
                show(path, found)
                0
            end

            def record(found, place, id)
                return unless found

                ThreadsEvents.record(
                    mechanism: "threads", event: "wrong-session-matched",
                    ref: found.code, ledger_id: id, path: journal.path,
                    err: @err,
                    detail: "typed at #{place}; looks like #{found.address} " \
                            "#{found.code} (#{found.score} words, here " \
                            "#{found.here})"
                )
            end

            def show(path, found)
                if @opts[:json]
                    @out.puts JSON.generate(document(path, found))
                elsif found
                    @out.puts "this looks like #{File.basename(found.place)}" \
                              "'s thread #{found.code} (#{found.title})"
                end
            end

            def document(path, found)
                { schema: Render::Json::SCHEMA, kind: "match",
                  path: Address.parse(path).to_s,
                  match: found && { place: found.place,
                                    address: found.address, code: found.code,
                                    title: found.title, score: found.score,
                                    shared: found.shared.sort,
                                    here: found.here } }
            end
        end
    end
end
