# frozen_string_literal: true

require_relative "helper"
require_relative "../support/viewer_stub"
require "ledger/viewer_probe"

# The probe of the viewer's health URL: up on a 200 `ok`, down with a
# reason when the viewer refuses, answers wrongly or does not answer in
# time; and the URL, given, off, or built from the viewer's settings.
class ViewerProbeTest < Minitest::Test
    Probe = Ledger::ViewerProbe

    def test_a_viewer_that_answers_ok_is_up
        ViewerStub.run(:ok) do |stub|
            result = Probe.probe(stub.url)

            assert result.up
            assert_nil result.reason
            assert_equal 1, stub.hits
        end
    end

    def test_a_viewer_that_refuses_the_connection_is_down
        ViewerStub.run(:gone) do |stub|
            result = Probe.probe(stub.url)

            refute result.up
            assert_equal "connection refused", result.reason
        end
    end

    def test_a_viewer_that_does_not_answer_in_time_is_down
        ViewerStub.run(:hang) do |stub|
            started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
            result = Probe.probe(stub.url, timeout: 0.3)
            took = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started

            refute result.up
            assert_equal "no answer within 0.3 s", result.reason
            assert_operator took, :<, 1.5
        end
    end

    def test_an_answer_that_is_not_200_ok_is_down
        ViewerStub.run(:sick) do |stub|
            result = Probe.probe(stub.url)

            refute result.up
            assert_equal "answered 503, not 200 ok", result.reason
        end
    end

    def test_a_url_that_is_no_url_is_down_not_raised
        refute Probe.probe("http://exa mple/health").up
    end

    def test_the_given_url_is_used_as_it_is
        assert_equal "http://127.0.0.1:9/x",
                     Probe.url("LEDGER_VIEWER_URL" => " http://127.0.0.1:9/x ")
    end

    def test_off_asks_for_no_probe
        assert_nil Probe.url("LEDGER_VIEWER_URL" => "off")
    end

    def test_the_url_is_built_from_the_bind_of_the_settings
        assert_equal "http://127.0.0.1:4590/health", configured({})
    end

    def test_the_local_file_wins_and_tls_and_prefix_count
        local = "{ bind: ['tcp://0.0.0.0:4600'], tls: {}, prefix: '/led' }"

        assert_equal "https://localhost:4600/led/health", configured(local)
    end

    private

    # The URL built with LEDGER_VIEWER_URL unset and the local file
    # LOCAL (Ruby text) in a directory of its own; nothing is requested.
    def configured(local)
        Dir.mktmpdir("viewer-probe") do |dir|
            file = File.join(dir, "app.local.rb")
            File.write(file, local.is_a?(String) ? local : local.inspect)
            kept = ENV.values_at("LEDGER_VIEWER_URL", "LEDGER_VIEWER_LOCAL")
            ENV.delete("LEDGER_VIEWER_URL")
            ENV["LEDGER_VIEWER_LOCAL"] = file
            Probe.url
        ensure
            ENV["LEDGER_VIEWER_URL"], ENV["LEDGER_VIEWER_LOCAL"] = kept
        end
    end
end
