# frozen_string_literal: true

require "ledger/relations_write"

module Ledger
    module Commands
        # `under PATH [PARENT] [--related LEDGER]... [--unrelated LEDGER]...
        # [--dry-run]`: where a live ledger sits among the others. PARENT is
        # `LEDGER` or `LEDGER:G<n>` (a live ledger's address or `L<id>`, and
        # one of its goals) to make it, or change it, a subproject, or
        # `none` to take it off; `--related` and `--unrelated` make and
        # remove links to other live ledgers. One event (`under`) that
        # undo takes back. Refused: a ledger under or related to itself, a
        # closed one, a loop, a goal that is done (RelationsWrite).
        class Under < CLI::Command
            USAGE = "PATH [PARENT]"
            SYNOPSIS = "PATH [LEDGER[:G<n>]|none] [--related LEDGER] " \
                       "[--unrelated LEDGER]"
            SUMMARY = "put a live ledger under another (a subproject of it, " \
                      "or of one of its goals), or take it off; relate it " \
                      "to other ledgers or not"
            WHAT = "LEDGER (an address or L<id>); repeatable"
            NOTHING = "nothing to do: give a PARENT, `none`, --related or " \
                      "--unrelated"

            private

            def flags(parser)
                dry_run(parser)
                parser.on("--related LEDGER", "link it to #{WHAT}") do |ledger|
                    (@opts[:related] ||= []) << ledger
                end
                parser.on("--unrelated LEDGER",
                          "remove its link to #{WHAT}") do |ledger|
                    (@opts[:unrelated] ||= []) << ledger
                end
            end

            def run(path, parent = nil)
                refuse(NOTHING) unless parent || @opts[:related] ||
                                       @opts[:unrelated]
                result = write(path) { apply(it, parent) }
                emit(result, path, lines: lines(result.after))
                0
            end

            def apply(change, parent)
                write = RelationsWrite.new(change)
                write.parent(parent) if parent
                @opts.fetch(:unrelated, []).each { write.unrelate(it) }
                @opts.fetch(:related, []).each { write.relate(it) }
            end

            # What the ledger now sits under and beside.
            def lines(snapshot)
                Relations.lines(Relations.read(journal.db, snapshot))
            end
        end
    end
end
