# frozen_string_literal: true

require "json"

# Reading the event stream of the viewer in a test: its frames, parsed,
# and the first chunks of its body.
module EventStreams
    private

    # [id, event name, data (parsed)] of a frame.
    def fields(frame)
        lines = frame.strip.lines.to_h { it.chomp.split(": ", 2) }
        [lines["id"], lines["event"], JSON.parse(lines["data"])]
    end

    # The Rack answer of GET PATH, signed in; EXTRA is more of its env.
    def stream(path, extra = {})
        jar = rack_mock_session.cookie_jar.to_hash
        cookie = jar.map { |name, value| "#{name}=#{value}" }.join("; ")
        env = Rack::MockRequest.env_for(
            path, Fixture::HOST.merge("HTTP_COOKIE" => cookie,
                                      "HTTP_ACCEPT" => "text/event-stream")
                               .merge(extra)
        )
        app.call(env)
    end

    # The first `count` chunks, `after_first` run once the first is in.
    def take(body, count, &after_first)
        chunks = []
        body.each do |chunk|
            chunks << chunk
            after_first&.call if chunks.length == 1
            break if chunks.length == count
        end
        chunks
    end
end
