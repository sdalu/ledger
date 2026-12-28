# frozen_string_literal: true

require "rack"
require "zlib"

module LedgerViewer
    # gzip for what the viewer sends as text: its pages, stylesheets,
    # scripts and JSON, to a client that accepts it, as one body with its
    # length. A body sent in pieces with no length is held by Firefox for
    # tens of milliseconds before the page sees it, on every fetch. The
    # event stream is not in the list and never is: it is never read
    # whole, and the page would hear of a change late. Outside Mount,
    # which rewrites a page's bytes and could not read them compressed.
    class Compress
        TYPES = %w[text/html text/css text/javascript
                   application/json].freeze

        # Neither carries a body to compress.
        BODILESS = [204, 304].freeze

        def self.wrap(app) = new(app)

        def initialize(app)
            @app = app
        end

        def call(env)
            status, headers, body = @app.call(env)
            return [status, headers, body] unless compress?(env, status,
                                                            headers)

            packed = Zlib.gzip(read(body))
            headers["content-encoding"] = "gzip"
            headers["content-length"] = packed.bytesize.to_s
            headers["vary"] = vary(headers["vary"])
            [status, headers, [packed]]
        end

        private

        def compress?(env, status, headers)
            env["REQUEST_METHOD"] != "HEAD" &&
                !BODILESS.include?(status) &&
                !headers.key?("content-encoding") &&
                TYPES.include?(type(headers)) && gzip?(env)
        end

        def type(headers)
            headers["content-type"].to_s.split(";").first.to_s.strip
        end

        def gzip?(env)
            accepted = Rack::Request.new(env).accept_encoding
            Rack::Utils.select_best_encoding(%w[gzip identity],
                                             accepted) == "gzip"
        end

        def read(body)
            text = +""
            body.each { text << it }
            text
        ensure
            body.close if body.respond_to?(:close)
        end

        def vary(given)
            names = given.to_s.split(",").map(&:strip).reject(&:empty?)
            return given if names.any? { it.casecmp?("accept-encoding") }

            [*names, "Accept-Encoding"].join(", ")
        end
    end
end
