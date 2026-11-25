# frozen_string_literal: true

require "fileutils"
require "json"

module Ledger
    # What the hooks see a delegate do, kept beside the journal in
    # `delegates/SESSION_ID`, one tab-separated line each and never in
    # the ledger's history (docs/journal.md, section 7):
    #
    #     B  MS  AGENT  ADDRESS  P<n>  GATES
    #                     an agent's first call, bound to the piece its
    #                     brief names (GATES: a JSON list of the commands
    #                     its `Gates:` header names)
    #     C  MS  AGENT  pre|post  TOOL  GATE
    #                     one tool call of the agent (GATE: the named
    #                     command a Bash call ran)
    #
    # The standard library alone: a hook writes it after every tool call.
    module Delegates
        # What was seen of the delegate working one piece; times are
        # epoch milliseconds, nil for what was not seen. `gate` is the
        # named command a delegate's call is running now, nil when none.
        Seen = Data.define(:first_call_at, :last_call_at, :last_tool, :gate,
                           :gate_since)

        # A session id is one path component, as EditRecord holds it.
        BARE = /\A[A-Za-z0-9][A-Za-z0-9_-]*\z/
        DEFAULT = "~/.local/state/orchestration/journal.db"
        # A delegate silent this long (ms) is quiet.
        QUIET = 20 * 60_000
        # A session's file untouched this long (s) is no longer read, and
        # is removed when another is written.
        STALE = 7 * 86_400

        module_function

        # The directory beside the journal file JOURNAL (default: the one
        # LEDGER_JOURNAL names, else the house default).
        def dir(journal = nil)
            journal ||= ENV.fetch("LEDGER_JOURNAL") do
                File.expand_path(DEFAULT)
            end
            File.join(File.dirname(journal), "delegates")
        end

        def file(session, journal = nil) = File.join(dir(journal), session)

        # One line appended to the session's file; the files of other
        # sessions untouched for STALE seconds are removed first.
        def append(session, *fields, journal: nil)
            return unless BARE.match?(session.to_s)

            FileUtils.mkdir_p(dir(journal))
            prune(journal, except: session)
            File.open(file(session, journal), "a") { it.puts fields.join("\t") }
        end

        def prune(journal, except:)
            Dir.glob(File.join(dir(journal), "*")).each do |path|
                next if File.basename(path) == except
                next unless Time.now - File.mtime(path) > STALE

                FileUtils.rm_f(path)
            end
        rescue SystemCallError
            nil
        end

        # The lines of the session's file, each split in its fields.
        def lines(session, journal: nil)
            path = file(session, journal)
            return [] unless File.file?(path)

            File.readlines(path, chomp: true).map { it.split("\t", -1) }
        end

        # {[address, "P<n>"] => Seen} over the session files touched in the
        # last STALE seconds.
        def read(journal = nil)
            found = {}
            Dir.glob(File.join(dir(journal), "*")).each do |path|
                next if Time.now - File.mtime(path) > STALE

                scan(File.readlines(path, chomp: true), found)
            end
            found
        rescue SystemCallError
            {}
        end

        # The mark of what `read` shows for ADDRESS at NOW, which moves
        # whenever a delegate's call, a gate or the quiet limit comes.
        def mark(seen, address, now, quiet:)
            seen.select { |(place, _), _| place == address }.map do |key, one|
                "#{key.last}:#{one.last_call_at}:#{one.gate_since}:" \
                    "#{quiet?(one, now, quiet:)}"
            end.sort.join(",")
        end

        # Whether a delegate has been silent for QUIET milliseconds since
        # its last call at NOW.
        def quiet?(seen, now, quiet:)
            last = seen.last_call_at || seen.first_call_at
            !seen.gate && !last.nil? && now - last >= quiet
        end

        def scan(lines, found)
            bound = {}
            lines.each do |line|
                kind, ms, *rest = line.split("\t", -1)
                at = Integer(ms.to_s, exception: false) or next
                case kind
                when "B" then bind(found, bound, at, rest)
                when "C" then called(found, bound, at, rest)
                end
            end
        end

        # A later agent on a piece replaces the earlier one's sight of it.
        def bind(found, bound, at, rest)
            agent, address, ref = rest
            bound[agent] = [address, ref]
            found[[address, ref]] =
                Seen.new(first_call_at: at, last_call_at: nil, last_tool: nil,
                         gate: nil, gate_since: nil)
        end

        def called(found, bound, at, rest)
            agent, phase, tool, gate = rest
            key = bound[agent] or return
            seen = found[key] or return

            found[key] = seen.with(**effect(at, phase, tool, gate))
        end

        # Any call moves the last call; a pre of a gate command opens it,
        # its post closes it.
        def effect(at, phase, tool, gate)
            change = { last_call_at: at, last_tool: tool }
            return change if gate.to_s.empty?
            return change.merge(gate:, gate_since: at) if phase == "pre"

            change.merge(gate: nil, gate_since: nil)
        end
    end
end
