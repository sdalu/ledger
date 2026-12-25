# frozen_string_literal: true

require "socket"

# A stand-in for the viewer's /health on a port of its own, never the
# viewer's: it answers, answers badly, hangs without answering, or is
# gone (a port nothing listens on). `hits` counts the requests it took.
class ViewerStub
    MODES = %i[ok sick hang gone].freeze

    attr_reader :hits

    # The stub in MODE while the block runs; the block gets it.
    def self.run(mode)
        stub = new(mode)
        yield stub
    ensure
        stub&.stop
    end

    def initialize(mode)
        @mode = mode
        @hits = 0
        @held = []
        @server = TCPServer.new("127.0.0.1", 0)
        @port = @server.addr[1]
        @server.close if mode == :gone
        @thread = Thread.new { serve } unless mode == :gone
    end

    def url = "http://127.0.0.1:#{@port}/health"

    def stop
        @thread&.kill
        @held.each(&:close)
        @server.close unless @server.closed?
    end

    private

    def serve
        loop do
            client = @server.accept
            @hits += 1
            respond(client)
        end
    end

    def respond(client)
        client.gets("\r\n\r\n")
        case @mode
        when :ok then reply(client, "200 OK", "ok\n")
        when :sick then reply(client, "503 Service Unavailable", "no\n")
        else @held << client
        end
    end

    def reply(client, status, body)
        client.write("HTTP/1.1 #{status}\r\ncontent-type: text/plain\r\n" \
                     "content-length: #{body.bytesize}\r\n" \
                     "connection: close\r\n\r\n#{body}")
        client.close
    end
end
