# frozen_string_literal: true

require "monitor"

require_relative "change_log"
require_relative "render/stamp"
require_relative "subscription"
require_relative "watch_moves"

module LedgerViewer
    # The one reader of the journal's live ledgers for every open stream:
    # a thread, started with the first stream, lists the ledgers once a
    # second, tells each ledger that moved with the item codes its events
    # touched (WatchMoves), and fans the change out to the streams
    # (Subscription). It keeps the last list, which /stamp answers from.
    # A tick that raises is said and the next one runs.
    class Watcher
        PERIOD = 1.0

        # `say` takes the line a failed tick is told in.
        def initialize(ledgers, period: PERIOD, say: ->(line) { warn line })
            @ledgers = ledgers
            @period = period
            @say = say
            @log = ChangeLog.new
            @moves = WatchMoves.new(ledgers)
            @subscriptions = []
            @guard = Monitor.new
            @lock = Mutex.new
        end

        # The live ledgers as the last tick read them.
        def entries
            start
            @entries
        end

        # The stamp of all of them, or of the ledger LID alone.
        def stamp(lid = nil) = stamp_of(entries, lid)

        # [the subscription, what it is owed first]: the changes after
        # RESUME (a Last-Event-ID), or one reset when that cannot be
        # told; without it, a reset when SINCE (the stamp the page was
        # drawn with, of the ledger LID or of all) is no longer current.
        def subscribe(resume: nil, since: nil, lid: nil)
            start
            @lock.synchronize do
                mailbox = Subscription.new(-> { @log.reset }) do |gone|
                    @lock.synchronize { @subscriptions.delete(gone) }
                end
                @subscriptions << mailbox
                [mailbox, owed(resume, since, lid)]
            end
        end

        # Reads the ledgers and tells the streams what moved.
        def tick
            @guard.synchronize do
                read = @ledgers.all
                moves = @moves.of(read)
                @lock.synchronize do
                    @entries = read
                    moves.each { |move| fan(@log.add(**move)) }
                end
            end
        end

        def start
            @guard.synchronize do
                return if @thread

                tick
                @wake = Queue.new
                @thread = Thread.new { run }
                at_exit { stop }
            end
        end

        # Ends the thread; a later `start` begins it again.
        def stop
            thread = @guard.synchronize { @thread } or return
            @wake << :stop
            thread.join(5)
            @guard.synchronize { @thread = nil }
        end

        private

        def run
            until @wake.pop(timeout: @period) == :stop
                begin
                    tick
                rescue StandardError => e
                    @say.call("ledger-viewer: watcher: #{e.class}: " \
                              "#{e.message}")
                end
            end
        end

        def owed(resume, since, lid)
            if resume
                @log.after(resume) || [@log.reset]
            elsif since && since != stamp_of(@entries, lid)
                [@log.reset]
            else
                []
            end
        end

        def stamp_of(read, lid)
            lid ? Render::Stamp.ledger(read, lid) : Render::Stamp.of(read)
        end

        def fan(change) = @subscriptions.each { it.push(change) }
    end
end
