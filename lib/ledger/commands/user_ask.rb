# frozen_string_literal: true

require "ledger/asks"
require "ledger/commands/user_ask_filing"
require "ledger/commands/user_ask_marking"
require "ledger/commands/user_ask_moves"
require "ledger/commands/tree_flags"
require "ledger/threads_events"

module Ledger
    module Commands
        # `user-ask PATH TITLE --quote TEXT [--under P<n>|O<n>|G<n>]
        # [--new]` files an ask of the user's, `U<n>`, titled in their
        # words; `user-ask PATH U<n>` with one of `--answer TEXT`,
        # `--read`, `--acted` or `--by U<m>` moves it through its states
        # (Asks, UserAskMoves); `user-ask PATH --not-an-ask QUOTE` says a
        # sentence of the user's is no ask (UserAskMarking). A title that
        # reads as an earlier ask's is refused with a pointer to it,
        # unless `--new`. Every change
        # records an `asks` event of the threads mechanisms
        # (ThreadsEvents). `ask` is taken by the questions, and the states
        # are one noun's, so the word is the noun's own, as `piece` is the
        # pieces'.
        class UserAsk < CLI::Command
            include UserAskFiling
            include UserAskMarking
            include UserAskMoves
            include TreeFlags

            USAGE = "PATH [TITLE|U<n>]"
            SYNOPSIS = "PATH TITLE --quote TEXT [--under ITEM] | " \
                       "PATH U<n> --answer TEXT|--read|--acted|--by U<n> | " \
                       "PATH --not-an-ask QUOTE"
            SUMMARY = "file an ask of the user's, titled in their words, or " \
                      "move one through its states: answered, read, acted " \
                      "on, superseded; or mark a sentence of theirs as no ask"
            OPTIONS = {
                quote: ["--quote TEXT", "the user's message the ask came " \
                                        "from, verbatim"],
                under: ["--under ITEM", "P<n>, O<n> or G<n>, the thread the " \
                                        "ask sits under"],
                answer: ["--answer TEXT", "the answer, in full"],
                by: ["--by U<n>", "the ask that replaces it: it is " \
                                  "superseded"],
                word: ["--word QUOTE", "with --read: the user's explicit " \
                                       "word, found in the transcript"],
                not_an_ask: ["--not-an-ask QUOTE",
                             "a sentence of the user's last message that " \
                             "is no ask"],
                said_in: Heard::SAID_IN
            }.freeze
            MODES = %i[answer read acted by].freeze
            FILING = %i[quote under new].freeze

            private

            def flags(parser)
                parser.on("--read", "the user read the answer") do
                    @opts[:read] = true
                end
                parser.on("--acted", "the answer was acted on") do
                    @opts[:acted] = true
                end
                parser.on("--new", "file it although an earlier ask reads " \
                                   "the same") { @opts[:new] = true }
                take_flag(parser)
                dry_run(parser)
            end

            def run(path, subject = nil)
                return mark(path, subject) if @opts[:not_an_ask]
                subject!(subject)

                modes = MODES.select { @opts.key?(it) }
                return move(path, subject, modes) if Asks::ID.match?(subject)

                unless modes.empty?
                    refuse("--#{modes.first} is for an ask U<n>, not a new one")
                end
                file(path, subject)
            end

            # An existing ask moved by the one of MODES given.
            def move(path, id, modes)
                return tree_alone(path, id) { tree_line(it, id) } if
                    modes.empty? && tree?

                mode = move_of(id, modes)
                result = write(path, own: id) do |change|
                    send(:"do_#{mode}", change, Asks.find(change, id))
                end
                report(result, path, ask_of(result, id))
                0
            end

            # The one move given, refused when the flags do not fit it.
            def move_of(id, modes)
                unless modes.one?
                    refuse("#{id} takes one of --answer, --read, --acted " \
                           "or --by")
                end
                filing = FILING.find { @opts.key?(it) }
                refuse("--#{filing} is for a new ask") if filing
                moves_alone!(modes.first)
                modes.first
            end

            # Only a read has a word to give; a read, an act or a supersede
            # has an entry to take.
            def moves_alone!(mode)
                refuse("--word is for --read") if mode != :read && @opts[:word]
                refuse("--take is for --read, --acted or --by") if
                    !%i[read acted by].include?(mode) && takes.any?
            end

            def report(result, path, row)
                lines = [Asks.line(row)]
                lines << take_line(result.after, takes) if takes.any? &&
                                                           !result.dry
                emit(result, path, first: Asks.id(row), lines:)
                record(result, result.value.event, row, result.value.detail)
            end

            def ask_of(result, id)
                result.after.asks.find { Asks.id(it) == id }
            end

            def tree_line(result, id) = [Asks.line(ask_of(result, id))]

            # An ask's parent is the item it is filed under (--under).
            def tree_parent? = false

            # The `asks` event EVENT of ROW, in the journal this command
            # wrote; the item it sits under is its ref when a piece or a
            # question.
            def record(result, event, row, detail)
                return if result.dry

                ref = Asks.under_ref(result.after, row)
                ref = nil unless ThreadsEvents::REF.match?(ref.to_s)
                note(event, detail, ledger_id: result.after.ledger_id, ref:)
            end

            def note(event, detail, **where)
                ThreadsEvents.record(mechanism: "asks", event:, detail:,
                                     path: journal.path, err: @err, **where)
            end
        end
    end
end
