# frozen_string_literal: true

require "fileutils"

require "ledger/delegates"
require "ledger/threads_events"
require "ledger/viewer_probe"

module Ledger
    # What the practice knows of the viewer, kept beside the journal in
    # `viewer/` and never in a ledger (docs/journal.md, section 7):
    #
    #     viewer/probe       the last probe: MS, up|down, URL, reason,
    #                        tab-separated; shared by every session
    #     viewer/up/SESSION  the user's word "the viewer is up", filed by
    #                        that session (`viewer-status --up`)
    #
    # A status line asks `down?`, which reads the last probe while it is
    # younger than TTL and probes anew otherwise, so a run of status
    # lines costs one request per TTL, not one each. A probe that finds
    # the viewer down is recorded as `replies.viewer-down` for the
    # ledger asking. The user's word overrides a down viewer for the
    # session that filed it, and for no other; a file untouched for
    # STALE seconds is no longer read and is removed when another is
    # written.
    module ViewerState
        # Milliseconds a probe stays the answer.
        TTL = 30_000
        STALE = 7 * 86_400
        BARE = Delegates::BARE

        module_function

        def dir(journal) = File.join(File.dirname(journal), "viewer")

        def probe_file(journal) = File.join(dir(journal), "probe")

        def up_file(journal, session) = File.join(dir(journal), "up", session)

        # The last probe's Result when it is of URL and younger than TTL.
        def kept(journal, url, now)
            at, state, seen, reason = File.read(probe_file(journal))
                                          .chomp.split("\t", 4)
            return unless seen == url && now - Integer(at) < TTL

            ViewerProbe::Result.new(up: state == "up", reason: reason.to_s)
        rescue SystemCallError, ArgumentError, TypeError
            nil
        end

        # URL probed now, and the result kept: to a temp path, renamed.
        def probed(journal, url, now)
            result = ViewerProbe.probe(url)
            state = result.up ? "up" : "down"
            file = probe_file(journal)
            FileUtils.mkdir_p(File.dirname(file))
            tmp = "#{file}.#{Process.pid}"
            File.write(tmp, "#{[now, state, url, result.reason].join("\t")}\n")
            File.rename(tmp, file)
            result
        end

        # The viewer's Result: the kept one, else a probe (always one
        # with `fresh`); nil when the probe is off. A second value says
        # whether it probed.
        def read(journal, fresh: false, now: Outcomes.now)
            url = ViewerProbe.url or return
            kept = kept(journal, url, now) unless fresh
            return [kept, false] if kept

            [probed(journal, url, now), true]
        end

        # Whether the status line of the ledger LEDGER_ID says the viewer
        # is down for SESSION: the probe finds it down and the user has
        # not said it is up. A probe that finds it down is recorded
        # unless RECORD is false (a caller inside a transaction).
        def down?(journal:, session:, ledger_id: nil, record: true)
            result, probed = read(journal)
            return false if result.nil? || result.up
            note(journal, result, ledger_id, session) if probed && record
            !up_said?(session, journal)
        end

        # `down?` for the status line a command shows of SNAPSHOT, through
        # its open JOURNAL: a probe found down is not recorded inside a
        # transaction of the caller's, whose lock the outcome would wait out.
        def shown?(journal, snapshot)
            down?(journal: journal.path, session: Outcomes.session,
                  ledger_id: snapshot.ledger_id,
                  record: !journal.db.in_transaction?)
        end

        def note(journal, result, ledger_id, session)
            ThreadsEvents.record(mechanism: "replies", event: "viewer-down",
                                 detail: result.reason, ledger_id:, session:,
                                 path: journal, err: nil)
        end

        def up_said?(session, journal)
            return false unless BARE.match?(session.to_s)

            file = up_file(journal, session)
            File.file?(file) && Time.now - File.mtime(file) < STALE
        end

        # SESSION's word filed; the words of sessions silent for STALE
        # seconds removed.
        def say_up(session, journal)
            file = up_file(journal, session)
            FileUtils.mkdir_p(File.dirname(file))
            FileUtils.touch(file)
            Dir.each_child(File.dirname(file)) do |name|
                other = File.join(File.dirname(file), name)
                File.delete(other) if name != session &&
                                      Time.now - File.mtime(other) >= STALE
            end
        end
    end
end
