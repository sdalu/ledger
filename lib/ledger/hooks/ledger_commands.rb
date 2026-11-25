# frozen_string_literal: true

require "ledger/hooks/git_commands"

module Ledger
    module Hooks
        # The bin/ledger commands a shell command runs, read by its words
        # as GitCommands reads git (past nice, timeout, low-priority,
        # env, `sh -c`, `eval` and `$( )`): the launcher is `ledger` by
        # its basename, or `sh bin/ledger`. A Call is the subcommand and
        # the words after it; a command with no subcommand (a bare
        # `ledger`, `ledger --help`) has the action nil.
        #
        #     LedgerCommands.in("nice bin/ledger check --peek A")
        #     # => [#<data Call action="check", args=["--peek", "A"]>]
        module LedgerCommands
            Call = Data.define(:action, :args)

            module_function

            # -> the Calls of COMMAND, in the order they are written.
            def in(command)
                GitCommands.programs(command).filter_map do |program|
                    words = launched(program)
                    words && call(words)
                end
            end

            # The words after the launcher, nil when PROGRAM is not it.
            def launched(program)
                args = program.args
                return args if program.name == "ledger"
                return unless GitCommands::SHELLS.include?(program.name) &&
                              args.first &&
                              File.basename(args.first) == "ledger"

                args.drop(1)
            end

            def call(words)
                at = words.index { !it.start_with?("-") }
                Call.new(action: at && words[at],
                         args: words.drop((at || -1) + 1))
            end
        end
    end
end
