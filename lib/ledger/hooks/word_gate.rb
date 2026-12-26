# frozen_string_literal: true

require "open3"

require "ledger/commit_word"
require "ledger/hooks/git_commands"
require "ledger/hooks/ledgers"
require "ledger/hooks/main"
require "ledger/hooks/push_word"
require "ledger/hooks/series_push"
require "ledger/hooks/tool_input"

module Ledger
    module Hooks
        # PreToolUse on Bash, in the main session only (a payload with an
        # agent_id is a delegate's): a git commit, merge or push in a
        # repository whose project has a live ledger is refused unless
        # the user's word is on file for it.
        #
        # - commit: some piece was given its commit word and holds no
        #   commit yet (that word is unspent).
        # - merge: some piece was given its commit word or its merge word
        #   and holds no commit yet; the merge commit, recorded on the
        #   piece as any commit is (CommitRecord), spends it. A merge
        #   with nothing to land, HEAD..BRANCH empty, passes. A merge
        #   word lets no `git commit` through.
        # - push: some piece was given its push word after the last push
        #   to the same remote this hook let through for the repository
        #   (PushWord); an allowed push records the remote and the time.
        #   The push word of a series (SeriesPush) is also given once
        #   every piece the series names holds a commit; the push spends
        #   it, recorded as an outcome.
        #
        # No live ledger, a delegate, or any other command passes
        # silently.
        module WordGate
            GIT = Hooks::CONCERN.fetch("word-gate")
            ENDS = %w[--abort --continue --quit].freeze
            OPTION_VALUE = %w[-m -s -X -F --into-name].freeze

            module_function

            def call(payload)
                command = ToolInput.text(payload, "command")
                return Answer.pass unless payload["tool_name"] == "Bash" &&
                                          payload["agent_id"].to_s.empty? &&
                                          GIT.match?(command)

                pushes = []
                reason = first_refusal(payload, command, pushes)
                return Answer.deny("Refused: #{reason}.") if reason

                PushWord.record(pushes)
                SeriesPush.spend(pushes.flat_map { it[2] })
                Answer.pass
            end

            # The first reason a call of COMMAND is refused, nil when all
            # go; every call is decided before anything is recorded.
            def first_refusal(payload, command, pushes)
                GitCommands.in(command).filter_map do |call|
                    refusal(payload, call, pushes)
                end.first
            end

            # -> why CALL may not go, nil when it may. A push it allows is
            # added to PUSHES as [top, remote, series spent]; the caller
            # records them only once every call of the command is allowed.
            def refusal(payload, call, pushes)
                dir = File.expand_path(call.dir.to_s, cwd(payload))
                found = Ledgers.read(payload.merge("cwd" => dir))
                return if found.empty?

                case call.action
                when "commit" then unspent(found, "commit")
                when "merge" then merging(found, call, dir)
                else pushed(found, dir, call, pushes)
                end
            end

            def merging(found, call, dir)
                return unless landing?(call, dir)

                unspent(found, "merge", CommitWord::MERGE)
            end

            def cwd(payload)
                payload["cwd"].to_s.empty? ? Dir.pwd : payload["cwd"].to_s
            end

            def unspent(found, action, words = CommitWord::COMMIT)
                open = given(found, words).any? do |ledger, piece|
                    ledger.derive.commits(piece).empty?
                end
                return if open

                "git #{action} needs the user's #{words.join(" or ")} " \
                    "word: no piece of #{found.map(&:address).join(", ")} " \
                    "was given one that holds no commit yet"
            end

            # The push word is spent, for the remote the push names, by
            # the push it allows; a second push of the command to the same
            # remote finds it spent.
            def pushed(found, dir, call, pushes)
                top = PushWord.top(dir)
                remote = PushWord.remote(dir, call.args)
                spent = allowance(found, top, remote, pushes)
                if spent
                    pushes << [top, remote, spent]
                    return
                end

                "git push needs the user's push word: none was given on " \
                    "a piece of #{found.map(&:address).join(", ")} since " \
                    "the last push to #{remote}"
            end

            # The series the push to REMOTE spends, [] when a push word of
            # a piece allows it; nil when no word does, or when PUSHES holds
            # a push of the command to it.
            def allowance(found, top, remote, pushes)
                return if pushes.any? { it.first(2) == [top, remote] }
                return [] if PushWord.unspent?(found, top, remote)

                ready = SeriesPush.ready(found)
                ready unless ready.empty?
            end

            # The [ledger, piece] pairs given one of the WORDS.
            def given(found, words)
                found.flat_map do |ledger|
                    ledger.derive.pieces.filter_map do |piece|
                        [ledger, piece] if
                            CommitWord.given?(ledger.snapshot, piece, words)
                    end
                end
            end

            # Whether the merge of CALL's operands lands a commit in the
            # repository at DIR; false when none, or when they cannot be
            # told.
            def landing?(call, dir)
                return false if call.args.intersect?(ENDS)

                operands(call.args).any? do |branch|
                    !lines(dir, "rev-list", "HEAD..#{branch}").empty?
                end
            end

            def operands(args)
                skip = false
                args.reject do |arg|
                    gone = skip || arg.start_with?("-")
                    skip = !skip && OPTION_VALUE.include?(arg)
                    gone
                end
            end

            def lines(dir, *)
                return [] unless File.directory?(dir)

                out, _, status = Open3.capture3("git", "-C", dir, *)
                status.success? ? out.lines(chomp: true) : []
            end
        end
    end
end
