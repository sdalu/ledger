# frozen_string_literal: true

require "json"

require "ledger/commands/threads_report_view"
require "ledger/threads_baseline"
require "ledger/threads_report"

module Ledger
    module Commands
        # `threads-report [PATH] [--since DATE] [--json] [--baseline FILE]`:
        # per mechanism of the threads design (ThreadsEvents), over the
        # rows of kind `threads` of the window (from DATE, local midnight;
        # every row by default) of every ledger or one (a live address, or
        # `L<id>`): the events fired, those counted as acted on, and the
        # measure the mechanism targets as the window gives it beside the
        # baseline's, `not measured yet` where it cannot be computed.
        # Reads only: no event, no beat, no outcome.
        class ThreadsReport < CLI::Command
            USAGE = "[PATH]"
            SYNOPSIS = "[PATH] [--since DATE] [--baseline FILE] [--json]"
            SUMMARY = "read-only: per mechanism of the threads design, " \
                      "the events fired and those acted on over a window, " \
                      "and the measure it targets beside the baseline's"
            # The environment variable naming the baseline file when
            # --baseline names none.
            ENV_BASELINE = "LEDGER_THREADS_BASELINE"
            LEDGER = /\AL([1-9]\d*)\z/
            ISO = /\A\d{4}-\d\d-\d\d\z/

            private

            def flags(parser)
                parser.on("--since DATE", "the window starts at DATE, " \
                                          "YYYY-MM-DD (all rows by " \
                                          "default)") { |d| @opts[:since] = d }
                parser.on("--baseline FILE", "the baseline table to read " \
                                             "(LEDGER_THREADS_BASELINE " \
                                             "by default)") do |f|
                    @opts[:baseline] = f
                end
                parser.on("--json", "JSON v1") { @opts[:json] = true }
            end

            def run(path = nil)
                base = baseline
                lines = ::Ledger::ThreadsReport.new(
                    journal.db, ids: path && [ledger(path)[:id]],
                                since_ms: since, baseline: base
                ).lines
                view = ThreadsReportView.new(lines, given: !base.nil?)
                @opts[:json] ? json(view, base) : text(view)
                0
            end

            def ledger(path)
                match = LEDGER.match(path)
                (match && journal.ledger_by_id(match[1].to_i)) ||
                    journal.ledger(path)
            end

            # The window's start in epoch milliseconds, nil for none.
            def since
                text = @opts[:since]
                return unless text

                refuse("--since wants YYYY-MM-DD, not #{text}") unless
                    ISO.match?(text)
                y, m, d = text.split("-").map(&:to_i)
                (Time.new(y, m, d).to_r * 1000).to_i
            rescue ArgumentError
                refuse("--since wants a real date, not #{text}")
            end

            def baseline
                file = @opts[:baseline]
                file ||= ENV.fetch(ENV_BASELINE, "")
                return if file.empty?

                ThreadsBaseline.read(file)
            rescue ThreadsBaseline::Unreadable, SystemCallError => e
                refuse("baseline: #{e.message}")
            end

            def json(view, base)
                @out.puts JSON.generate(
                    schema: Render::Json::SCHEMA, kind: "threads-report",
                    since: @opts[:since], baseline: base&.path,
                    mechanisms: view.json
                )
            end

            def text(view)
                from = " since #{@opts[:since]}" if @opts[:since]
                @out.puts "threads-report#{from}", *view.text
            end
        end
    end
end
