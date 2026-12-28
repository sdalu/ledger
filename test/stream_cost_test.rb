# frozen_string_literal: true

require "logger"
require "stringio"

require "test_helper"

# Open streams do not read the journal: the watcher does, once a tick for
# all of them.
class StreamCostTest < ViewerTest
    def test_streams_cost_the_journal_no_query
        watcher = LedgerViewer::Watcher.new(app.settings.ledgers, period: 60)
        watcher.start

        assert_empty(queries { open_streams(watcher, 5) })
        watcher.stop
    end

    private

    # What the journal is asked while the streams of BLOCK listen.
    def queries
        log = StringIO.new
        @journal.db.loggers << Logger.new(log)
        streams = yield
        sleep 0.5
        streams.each(&:kill)
        log.string
    ensure
        @journal.db.loggers.clear
    end

    def open_streams(watcher, count)
        events = LedgerViewer::Events.new(watcher, quiet: 0.05)
        Array.new(count) { Thread.new { events.each { |_| nil } } }
    end
end
