# frozen_string_literal: true

require "fileutils"
require "open3"
require "sequel"

require "ledger"
require "ledger/commit_word"
require "ledger/text/awaits"

module Ledger
    module Hooks
        # The user's push word, read from the same `word` decisions as
        # CommitWord (a decision by user, body `P<n>: "WORDS"`, WORDS
        # naming push, with a led_to edge to the piece). A push word is
        # unspent for a remote while it is newer than the last push to
        # that remote the word-gate hook let through, kept in `pushes`
        # beside the journal file, one `TOP<TAB>REMOTE<TAB>MILLISECONDS`
        # line per repository and remote, so one word pushes each remote
        # once. A line of two fields, `TOP<TAB>MILLISECONDS`, counts for
        # every remote of the repository.
        module PushWord
            ANY = "*"
            VALUE_OPTIONS = %w[-o --push-option --repo --receive-pack
                               --exec].freeze

            module_function

            # Whether a push word was filed on a piece of FOUND after the
            # last allowed push of the repository TOP to REMOTE.
            def unspent?(found, top, remote)
                since = pushed(top, remote)
                filed(found).any? { it > since }
            end

            # The times (ms) the push word was filed on pieces of FOUND.
            def filed(found)
                events = found.flat_map do |ledger|
                    ledger.derive.pieces.flat_map do |piece|
                        links(ledger.snapshot, piece).map { it[:event_id] }
                    end
                end
                times(events)
            end

            def links(snapshot, piece)
                snapshot.links.select do |link|
                    link[:kind] == "led_to" && link[:to_kind] == "P" &&
                        link[:to_row] == piece[:id] &&
                        push?(CommitWord.decision(snapshot, link[:from_row]))
                end
            end

            def push?(row)
                return false unless row && row[:by] == "user"

                words = CommitWord::BODY.match(row[:body])&.[](:words).to_s
                Text::Awaits.split(words).map(&:strip).include?("push")
            end

            def times(events)
                db = Sequel.sqlite(Journal.path, readonly: true)
                db[:events].where(id: events).select_map(:at)
            ensure
                db&.disconnect
            end

            # The top of the repository at DIR, DIR itself when git does
            # not tell.
            def top(dir)
                out, _, status = Open3.capture3("git", "-C", dir,
                                                "rev-parse", "--show-toplevel")
                status.success? ? out.chomp : dir
            rescue SystemCallError
                dir
            end

            # The remote a `git push` with ARGS in the repository at DIR
            # names: `--repo`, else the first operand; with none, the
            # push remote of the current branch (`branch.B.pushRemote`,
            # `remote.pushDefault`, `branch.B.remote`), else "origin".
            def remote(dir, args)
                named(args) || configured(dir) || "origin"
            end

            def named(args)
                repo = args.find { it.start_with?("--repo=") }
                repo&.delete_prefix("--repo=") || operands(args).first
            end

            # The words of ARGS that are no option nor an option's value.
            def operands(args)
                skip = false
                args.reject do |arg|
                    gone = skip || arg.start_with?("-")
                    skip = !skip && VALUE_OPTIONS.include?(arg)
                    gone
                end
            end

            def configured(dir)
                keys = config_keys(git(dir, "branch", "--show-current"))
                keys.map { git(dir, "config", "--get", it) }.find { !it.empty? }
            end

            # The settings naming a push remote, most specific first.
            def config_keys(branch)
                own = branch.empty? ? [] : ["branch.#{branch}"]
                own.map { "#{it}.pushRemote" } + ["remote.pushDefault"] +
                    own.map { "#{it}.remote" }
            end

            def git(dir, *)
                out, _, status = Open3.capture3("git", "-C", dir, *)
                status.success? ? out.chomp : ""
            rescue SystemCallError
                ""
            end

            # The time (ms) of the last allowed push of TOP to REMOTE, 0
            # for none.
            def pushed(top, remote)
                times = entries.filter_map do |key, name, time|
                    time.to_i if key == top && [remote, ANY].include?(name)
                end
                times.max || 0
            end

            # The [TOP, REMOTE, MILLISECONDS] lines of `pushes`; a
            # two-field line reads as applying to every remote.
            def entries
                return [] unless File.file?(memory)

                File.readlines(memory, chomp: true).map do |line|
                    fields = line.split("\t")
                    fields.size == 2 ? [fields[0], ANY, fields[1]] : fields
                end
            end

            def memory = File.join(File.dirname(Journal.path), "pushes")

            # Remembers the PUSHES ([top, remote, ...] entries) allowed
            # now, in one write; nothing is written for none.
            def record(pushes)
                return if pushes.empty?

                spots = pushes.map { it.first(2) }
                kept = entries.reject { spots.include?(it.first(2)) }
                now = Write.now.to_s
                write(kept + spots.map { |top, remote| [top, remote, now] })
            end

            # LINES written to a temp path and renamed: an interrupt
            # leaves the old record or the new.
            def write(lines)
                FileUtils.mkdir_p(File.dirname(memory))
                tmp = "#{memory}.#{Process.pid}"
                File.write(tmp, lines.map { "#{it.join("\t")}\n" }.join)
                File.rename(tmp, memory)
                nil
            end
        end
    end
end
