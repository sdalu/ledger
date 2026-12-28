# frozen_string_literal: true

require "rack"

module LedgerViewer
    # The viewer under a path (`prefix`, Config), behind a proxy that
    # passes the path through. The application and its pages speak from
    # the root: routes match the path below the prefix (Rack::URLMap
    # moves it to SCRIPT_NAME), and every root-relative URL a page of the
    # viewer writes in an attribute (href, src, action, data-*) gets the
    # prefix here, in one place, rather than in each template and
    # builder. A redirect is built by Sinatra's `to`, which reads
    # SCRIPT_NAME itself. A picture's files are served as their session
    # made them, never rewritten: only the viewer's own pages, the ones
    # carrying the page policy (Headers::PAGE_CSP) or no policy at all
    # (the error pages), are.
    class Mount
        # A quoted attribute value starting with one slash: an escaped
        # quote in a ledger's text is &#x27; or &quot;, never matched.
        URL = %r{\b((?:href|src|action|data-[a-z-]+)=")/(?!/)}

        # `given` as the prefix setting: "" or a path with a leading
        # slash and no trailing one; another is refused at boot.
        def self.prefix(given)
            path = given.to_s.strip.chomp("/")
            return "" if path.empty?

            path = "/#{path}" unless path.start_with?("/")
            return path if path.match?(%r{\A(?:/[\w.~-]+)+\z})

            raise ConfigError, "prefix: a path, /name, not #{given}"
        end

        # `text` with the prefix in each root-relative URL it writes in an
        # attribute (URL); a page's, and a script's or a stylesheet's.
        def self.prefixed(text, prefix)
            return text if prefix.empty?

            text.gsub(URL) { "#{it[0..-2]}#{prefix}/" }
        end

        # The Rack app serving `app` at `prefix` ("" or "/path"); the app
        # itself when there is none.
        def self.at(prefix, app)
            return app if prefix.empty?

            Rack::URLMap.new(prefix => new(prefix, app))
        end

        def initialize(prefix, app)
            @prefix = prefix
            @app = app
        end

        def call(env)
            status, headers, body = @app.call(env)
            return [status, headers, body] unless page?(headers)

            text = +""
            body.each { text << it }
            body.close if body.respond_to?(:close)
            text = self.class.prefixed(text, @prefix)
            headers["content-length"] = text.bytesize.to_s
            [status, headers, [text]]
        end

        private

        def page?(headers)
            type = headers["content-type"].to_s
            policy = headers["content-security-policy"]
            type.start_with?("text/html") &&
                (policy.nil? || policy == Headers::PAGE_CSP)
        end
    end
end
