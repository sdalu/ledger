# frozen_string_literal: true

require "net/http"
require "openssl"
require "timeout"
require "uri"

require "ledger_viewer"
require "ledger_viewer/config"

module Ledger
    # Whether the viewer answers: one request for its health URL, with a
    # short timeout. The URL is `$LEDGER_VIEWER_URL` as given, else built
    # from the viewer's own settings (config/app.rb and the local file,
    # read as the viewer reads them): the first `bind` address, https when
    # `tls` is set, under `prefix`. `LEDGER_VIEWER_URL=off` asks for no
    # probe at all (the suites say it, so that none reaches a viewer).
    # Read only; the standard library and the viewer's config reader.
    #
    #     Ledger::ViewerProbe.probe(Ledger::ViewerProbe.url)
    #     # => #<data Result up=false, reason="connection refused">
    module ViewerProbe
        # `reason` is nil for an answer that is up.
        Result = Data.define(:up, :reason)

        VARIABLE = "LEDGER_VIEWER_URL"
        OFF = "off"
        # Seconds the viewer has to answer, connecting and reading
        # together.
        TIMEOUT = 1.0
        HEALTH = "/health"
        # A bind host no request can name, and the name that stands for it.
        WILDCARD = { "0.0.0.0" => "localhost", "[::]" => "localhost" }.freeze

        module_function

        # The health URL; nil when the probe is off.
        def url(env = ENV)
            given = env.fetch(VARIABLE, "").strip
            return if given == OFF
            return given unless given.empty?

            configured
        end

        def configured
            given = settings
            address = Array(given.fetch(:bind)).first.to_s
                                               .delete_prefix("tcp://")
            host, _, port = address.rpartition(":")
            host = WILDCARD.fetch(host, host)
            scheme = given[:tls] ? "https" : "http"
            "#{scheme}://#{host}:#{port}#{given[:prefix]}#{HEALTH}"
        end

        # The viewer's settings, the local file's winning, as Config reads
        # them.
        def settings
            shared = LedgerViewer::Config.evaluate(
                LedgerViewer::Config.shared_file(LedgerViewer::Config::ROOT,
                                                 nil)
            )
            shared.merge(LedgerViewer::Config.evaluate(
                             LedgerViewer::Config.local_file(nil)
                         ))
        end

        # Up when URL answers 200 `ok` in time; else down, with why.
        def probe(url, timeout: TIMEOUT)
            Timeout.timeout(timeout) { answer(URI(url), timeout) }
        rescue Timeout::Error
            down("no answer within #{format("%g", timeout)} s")
        rescue Errno::ECONNREFUSED
            down("connection refused")
        rescue SystemCallError, SocketError, IOError, OpenSSL::SSL::SSLError,
               URI::InvalidURIError => e
            down(e.message.lines.first.to_s.chomp)
        end

        def answer(uri, timeout)
            http = Net::HTTP.new(uri.hostname, uri.port)
            http.open_timeout = http.read_timeout = timeout
            if uri.scheme == "https"
                http.use_ssl = true
                # The viewer's certificate is its own (rake tls); only an
                # answer is asked for here, never an identity.
                http.verify_mode = OpenSSL::SSL::VERIFY_NONE
            end
            reply = http.get(uri.request_uri)
            return Result.new(up: true, reason: nil) if ok?(reply)

            down("answered #{reply.code}, not 200 ok")
        end

        def ok?(reply) = reply.code == "200" && reply.body.to_s.strip == "ok"

        def down(reason) = Result.new(up: false, reason:)
    end
end
