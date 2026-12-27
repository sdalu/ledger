# frozen_string_literal: true

require "ledger/commands/allow_words"
require "ledger/commands/answer"
require "ledger/commands/word_carried"
require "ledger/grant"
require "ledger/grant_use"

module Ledger
    module Commands
        # `allow PATH commit,push,merge [--until DATE]`, `allow PATH
        # --revoke`: the user's standing grant on a ledger (Grant), one
        # row of `grants` that a new grant replaces and a revoke deletes.
        # The word-gate hook passes a commit, a push or a merge under
        # conditions of its own while it holds (Hooks::GrantGate). Only
        # the user's words file or revoke it, as they file a `word`
        # (AllowWords): a message of the user's in this session's
        # transcript newer than the last grant change, a viewer entry
        # (`--take N<n>`; the viewer's Revoke entry too, for a revoke), or
        # a word carried by another session (`--carried-by`, `--message`:
        # the message names the ledger and each action, or `revoke`).
        # `allow PATH --used ACTION [--pieces P<n>,...] --refs SHA,...` is
        # the filing of one use of the grant (GrantUse); it grants nothing.
        class Allow < CLI::Command
            include Taking
            include AllowWords
            include WordCarried
            prepend WordCarried::Entry

            USAGE = "PATH [ACTIONS]"
            SYNOPSIS = "PATH (ACTIONS [--until DATE] | --revoke) [--take N…]"
            SUMMARY = "the user's standing grant: ACTIONS (commit, push, " \
                      "merge) pass the word gate without a word on a piece, " \
                      "under its conditions, until DATE or until revoked; " \
                      "filed only from the user's words"
            OPTIONS = {
                until: ["--until DATE", "the last day it holds, YYYY-MM-DD " \
                                        "(no end by default)"],
                used: ["--used ACTION", "file one use of the grant, by the " \
                                        "hook (--pieces, --refs); grants " \
                                        "nothing"],
                pieces: ["--pieces LIST", "with --used: the P<n> it was " \
                                          "used on, comma-separated"],
                refs: ["--refs LIST", "with --used: the commits it " \
                                      "named, comma-separated"]
            }.merge(WordCarried::OPTIONS).freeze

            private

            def flags(parser)
                parser.on("--revoke", "end the grant") { @opts[:revoke] = true }
                take_flag(parser)
                dry_run(parser)
            end

            def run(path, actions = nil)
                if @opts.key?(:used) then used(path, actions)
                elsif @opts[:revoke] then revoke(path, actions)
                else grant(path, actions)
                end
                0
            end

            # The carried word names the actions given, or `revoke`; it
            # names no piece.
            def carrying(path, actions)
                @actions = actions
                super(path, nil)
            end

            def carried_words
                @opts[:revoke] ? ["revoke"] : Grant.parse(@actions)
            end

            def grant(path, text)
                actions = Grant.parse(text)
                last = Grant.day(@opts[:until]) if @opts.key?(:until)
                ids = takes
                result = write(path) do |change|
                    hear(change, ids, "grant")
                    file(change, actions, last)
                end
                phrase = Grant.phrase(result.value)
                report(result, path, "allowed: #{phrase}", ids)
            end

            def revoke(path, actions)
                bare!(actions)
                ids = takes
                result = write(path) do |change|
                    row = held(change) or refuse("no standing grant to revoke")
                    hear(change, ids, "revoke")
                    change.delete(:grants, row[:id])
                    row
                end
                phrase = Grant.phrase(result.value)
                report(result, path, "revoked: #{phrase}", ids)
            end

            # A revoke names no actions and no last day.
            def bare!(actions)
                refuse("--revoke names no actions") if actions
                refuse("--until goes with a grant, not --revoke") if
                    @opts.key?(:until)
            end

            def used(path, action)
                refuse("--used takes no actions after the path") if action
                result = write(path) do |change|
                    GrantUse.new(change, journal.db).call(
                        @opts[:used], list(:pieces), list(:refs)
                    )
                end
                emit(result, path, first: result.value)
            end

            def list(name) = @opts[name].to_s.split(/[,\s]+/).reject(&:empty?)

            def held(change)
                journal.db[:grants].where(ledger_id: change.ledger_id).first
            end

            def file(change, actions, last)
                old = held(change)
                columns = { actions: actions.join(","), until_date: last,
                            event_id: change.event_id }
                if old
                    change.update(:grants, old[:id], **columns)
                else
                    change.insert(:grants, **columns)
                end
                columns
            end

            # What is printed: WHAT was done, the entries taken, the status.
            def report(result, path, what, ids)
                lines = []
                lines << take_line(result.after, ids) if ids.any? && !result.dry
                emit(result, path, first: what, lines:)
            end
        end
    end
end
