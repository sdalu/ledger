# frozen_string_literal: true

require "ledger/thread_flags"

module Ledger
    module Checks
        # The thread rules: unopened-untouched, side-goals,
        # thread-untouched and duplicate-goal (ThreadFlags), each one a
        # warning rule that announces its flags as notes and has no
        # problems, so that neither a plain check, `--final` nor the
        # write path ever fails on one: a flag asks the user to split,
        # drop or close, which a finish does not wait for.
        class Threads
            HINTS = {
                "unopened-untouched" =>
                    "a noticed line or a planned piece untouched for " \
                    "#{ThreadFlags::UNOPENED_MS / ThreadFlags::DAY} days: " \
                    "`bin/ledger retire PATH Z<n> --why …` or " \
                    "`bin/ledger piece PATH P<n> --status dropped`, or " \
                    "open it; a warning only",
                "side-goals" =>
                    "a goal holding more than #{ThreadFlags::SIDE_GOALS} " \
                    "live goals under it: take one off with `bin/ledger " \
                    "goal PATH G<n> --parent none` and give it its own " \
                    "ledger, or mark it done; a warning only",
                "thread-untouched" =>
                    "a thread untouched for " \
                    "#{ThreadFlags::STALE_MS / ThreadFlags::DAY} days with " \
                    "live threads under it: split one into its own root " \
                    "(`--parent none`) or close it; a warning only",
                "duplicate-goal" =>
                    "two live ledgers at one place with the same goal: " \
                    "keep one and close the other; a warning only"
            }.freeze

            # One rule of ThreadFlags::RULES.
            def initialize(rule) = @rule = rule

            def problems(_derive) = []
            def final(_derive) = []
            def compared(_derive) = []

            # One line for each item the rule flags.
            def notes(derive)
                flags = derive.flags.select { it.rule == @rule }
                flags.map { "#{it.ref}: #{it.text}" }
            end
        end
    end
end
