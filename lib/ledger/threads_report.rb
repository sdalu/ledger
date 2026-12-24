# frozen_string_literal: true

require "ledger/threads_events"
require "ledger/transcript"

module Ledger
    # What `threads-report` prints, computed: per mechanism of
    # ThreadsEvents, over the rows of kind `threads` from SINCE_MS on
    # (over IDS, or every row when IDS is nil), the events counted, the
    # ones that mean acted on, and the measure the mechanism targets as
    # the window gives it, beside the baseline's.
    class ThreadsReport
        # A pause longer than this is not active time (the baseline's).
        GAP_MS = 30 * 60 * 1000
        HOUR_MS = 3_600_000
        # A message that is only a poll, as the baseline counted them.
        POLL = /\A\s*(remains|status|what remains|what('s| is) left|eta)
                 \b\W*\z/xi

        Line = Data.define(:mechanism, :counts, :fired, :acted, :measure)
        # `window` is nil when the measure cannot be computed yet.
        Measure = Data.define(:name, :baseline, :window)

        # BASELINE is a ThreadsBaseline or nil; ENV names the transcripts.
        def initialize(db, ids:, since_ms:, baseline:, env: ENV)
            @db = db
            @ids = ids
            @since_ms = since_ms
            @baseline = baseline
            @env = env
        end

        def lines
            @lines ||= ThreadsEvents::MECHANISMS.map do |name, mechanism|
                counts = mechanism.events.to_h { [it, count(name, it)] }
                acted = counts.slice(*mechanism.acted).values.sum
                Line.new(name, counts, counts.values.sum, acted,
                         measure(name, mechanism.measure))
            end
        end

        private

        # The rows of the window and ledgers.
        def scope
            rows = @db[:outcomes].where(kind: ThreadsEvents::KIND)
            rows = rows.where(ledger_id: @ids) if @ids
            rows = rows.where(Sequel[:at] >= @since_ms) if @since_ms
            rows
        end

        def rows
            @rows ||= scope.group_and_count(:rule)
                           .to_h { [it[:rule], it[:count]] }
        end

        def count(mechanism, event)
            rows.fetch(ThreadsEvents.rule(mechanism, event), 0)
        end

        def measure(mechanism, column)
            return unless column

            base = @baseline&.rate(column)
            window = column == "poll" && mechanism == "polls" ? polls : nil
            Measure.new(column, base, window)
        end

        # Polls typed per active hour in the transcripts of the sessions
        # that wrote a threads row in the window; nil when no transcript
        # was found or it holds no active time.
        def polls
            found = sessions.filter_map { transcript(it) }
            return if found.empty?

            rate(found.map { |t| window(t.messages) })
        end

        # Polls per active hour in LISTS of messages, one per session.
        def rate(lists)
            hours = lists.sum { active(it) } / HOUR_MS.to_f
            return unless hours.positive?

            lists.sum { |m| m.count { |_, text| POLL.match?(text) } } / hours
        end

        def sessions
            scope.exclude(session: nil).distinct.select_map(:session)
                 .reject { it.include?("/") }
        end

        def transcript(session)
            path = Transcript.locate(Transcript.projects(@env), "", session)
            Transcript.new(path) if path
        end

        def window(messages)
            return messages unless @since_ms

            messages.select { |at, _| at >= @since_ms }
        end

        # Milliseconds between consecutive MESSAGES, pauses over GAP_MS
        # left out.
        def active(messages)
            messages.map(&:first).each_cons(2).sum do |a, b|
                (b - a) <= GAP_MS ? b - a : 0
            end
        end
    end
end
