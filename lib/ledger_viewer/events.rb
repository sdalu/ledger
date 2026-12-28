# frozen_string_literal: true

module LedgerViewer
    # The live updates, as a Rack body: server-sent events. Each ledger
    # that moved is one "event: ledger" (its URL id, its version and the
    # item codes touched, JSON), with an id the client sends back as
    # Last-Event-ID when it reconnects, so that what it missed is sent, or
    # one "event: reset" when that cannot be told. A comment line goes
    # every QUIET seconds of silence, and the stream ends when the client
    # goes: a readable socket with nothing to read is a client that left,
    # which ends it at once rather than at the next write, so that its
    # thread is free for the next page. It runs no query: the Watcher
    # reads for every stream, and the thread sleeps until it is written to.
    # `wanted` is what the Watcher's `subscribe` is asked for: `resume`,
    # `since` and `lid`.
    class Events
        QUIET = 15

        def initialize(watcher, wanted = {}, quiet: QUIET, socket: nil)
            @watcher = watcher
            @wanted = wanted
            @quiet = quiet
            @socket = socket
        end

        def each(&)
            yield ": open\n\n"
            mailbox, owed = @watcher.subscribe(**@wanted)
            owed.each { yield frame(it) }
            listen(mailbox, &)
        ensure
            mailbox&.close
        end

        private

        def listen(mailbox)
            loop do
                ready = mailbox.wait(@quiet, @socket)
                mailbox.take.each { yield frame(it) }
                yield ":\n\n" if ready.empty?
                break if ready.include?(:socket) && !present?
            end
        end

        def frame(item)
            "id: #{item.id}\nevent: #{item.event}\ndata: #{item.data}\n\n"
        end

        # Whether the client is still there: what is readable is its
        # bytes, not its end.
        def present?
            !@socket.read_nonblock(4096).empty?
        rescue IO::WaitReadable
            true
        rescue EOFError, SystemCallError
            false
        end
    end
end
