# frozen_string_literal: true

module LedgerViewer
    # One open stream's mailbox: what the watcher pushed to it, and a pipe
    # that wakes the stream's thread when the first thing arrives, so the
    # thread sleeps in `wait` instead of polling.
    class Subscription
        LIMIT = 500

        def initialize(reset, &on_close)
            @reset = reset
            @on_close = on_close
            @pending = []
            @lock = Mutex.new
            @reader, @writer = IO.pipe
        end

        # Called by the watcher: a change, or the reset when the stream
        # has fallen LIMIT behind.
        def push(item)
            @lock.synchronize do
                woken = @pending.empty?
                @pending << item
                @pending = [@reset.call] if @pending.length > LIMIT
                @writer.write_nonblock("x") if woken
            end
        rescue IO::WaitWritable, IOError
            nil
        end

        # What is pending, emptied.
        def take
            @lock.synchronize do
                @reader.read_nonblock(1, exception: false)
                @pending.tap { @pending = [] }
            end
        end

        # Sleeps up to TIMEOUT seconds until something is pending or
        # SOCKET (the client's) is readable; the ones that are readable
        # (:pending, :socket), none on a timeout.
        def wait(timeout, socket = nil)
            watched = [@reader, socket&.to_io].compact
            ready, = IO.select(watched, nil, nil, timeout)
            return [] unless ready

            ready.map { it == @reader ? :pending : :socket }
        end

        def close
            @on_close&.call(self)
            [@reader, @writer].each(&:close)
        end
    end
end
