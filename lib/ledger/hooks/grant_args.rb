# frozen_string_literal: true

module Ledger
    module Hooks
        # The words of a git commit, push or merge read against what the
        # standing grant covers (GrantGate): only the options listed are
        # covered, any other makes a different command, which the grant
        # does not let through. What is left, the operands, is the
        # caller's to judge.
        #
        #     GrantArgs.parse(%w[-q origin main], GrantArgs::PUSH)
        #     # => [["origin", "main"], nil]
        module GrantArgs
            # The options a command is covered with: the switches, and
            # those taking a value.
            Options = Data.define(:flags, :values)

            COMMIT = Options.new(
                flags: %w[-q --quiet -v --verbose -s --signoff -n --no-verify
                          --allow-empty --allow-empty-message -e --edit
                          --no-edit --status --no-status],
                values: %w[-m --message -F --file]
            )
            PUSH = Options.new(
                flags: %w[-u --set-upstream -q --quiet -v --verbose -n
                          --dry-run --no-verify --progress --no-progress
                          --porcelain],
                values: []
            )
            MERGE = Options.new(
                flags: %w[--ff-only --ff --no-ff --no-edit --edit -q --quiet
                          --no-stat --stat -v --verbose --no-verify],
                values: %w[-m --message]
            )
            FORCE = /\A(?:-[^-]*f[^-]*|
                          --force(?:-with-lease|-if-includes)?(?:=.*)?)\z/x

            module_function

            # -> [operands, why]: the words of ARGS that are no option nor
            # an option's value, and nil; or the words so far and why an
            # option OPTIONS does not cover is none of the grant's.
            def parse(args, options)
                operands = []
                skip = false
                args.each do |arg|
                    next skip = false if skip

                    why, skip = option(arg, options)
                    return [operands, why] if why

                    operands << arg unless switch?(arg)
                end
                [operands, nil]
            end

            # Whether a push ARGS is forced: an option, or a refspec
            # given a `+`.
            def forced?(args)
                args.any? { FORCE.match?(it) || it.start_with?("+") }
            end

            def switch?(arg) = arg.start_with?("-") && arg != "-"

            # [why, whether the next word is this option's value].
            def option(arg, options)
                return [nil, false] unless switch?(arg)
                return long(arg, options) if arg.start_with?("--")

                short(arg, options)
            end

            def long(arg, options)
                name = arg.split("=", 2).first
                if options.values.include?(name)
                    return [nil, !arg.include?("=")]
                end

                [(covered(arg) unless options.flags.include?(name)), false]
            end

            # A cluster of short switches, `-qv`, ending in one that takes
            # a value: the rest of the word, or the next word.
            def short(arg, options)
                letters = arg[1..].chars
                letters.each_with_index do |letter, at|
                    name = "-#{letter}"
                    return [nil, at == letters.size - 1] if
                        options.values.include?(name)
                    return [covered(name), false] unless
                        options.flags.include?(name)
                end
                [nil, false]
            end

            def covered(option) = "the option #{option} is not covered"
        end
    end
end
