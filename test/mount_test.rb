# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"
require_relative "support/sends"

# The viewer behind a proxy, under a path: its pages' links carry the
# prefix, the proxy it trusts names the caller, and a form may come from
# the origin the proxy is reached at.
class MountTest < ViewerTest
    include LedgerFixture
    include Sends

    PREFIX = "/ledger"
    PROXY = "192.0.2.5"

    def through(caller)
        { "REMOTE_ADDR" => PROXY, "HTTP_FORWARDED" => "for=#{caller}" }
    end

    def mounted(**extra)
        config = Fixture.config(@dir, prefix: PREFIX, **extra)
        LedgerViewer::Mount.at(
            PREFIX, LedgerViewer::Web.configured(config, journal: @journal).new
        )
    end

    def signed_in_under_prefix
        token = LedgerViewer::Accounts.invite(@db, "alice")
        post_json("#{PREFIX}/session/invite", token:,
                                              password: Fixture::PASSWORD)
        post_json("#{PREFIX}/session/password",
                  name: "alice", password: Fixture::PASSWORD)
    end

    # A quoted attribute holding a root-relative URL without the prefix.
    UNPREFIXED = %r{(?:href|src|action|data-[a-z-]+)="/(?!ledger/)}

    def test_every_root_relative_url_of_a_page_carries_the_prefix
        @app = mounted
        signed_in_under_prefix
        %W[#{PREFIX}/ #{PREFIX}/l/#{@lid} #{PREFIX}/sign-in].each do |path|
            https path

            assert_predicate last_response, :ok?, path
            refute_match UNPREFIXED, last_response.body, path
            assert_length_kept
        end
    end

    def assert_length_kept
        assert_equal last_response.body.bytesize,
                     Integer(last_response.headers["content-length"])
    end

    def test_the_script_and_the_forms_are_told_the_prefix
        @app = mounted
        signed_in_under_prefix
        https "#{PREFIX}/l/#{@lid}"

        assert_includes last_response.body, %(data-root="#{PREFIX}/")
        assert_includes last_response.body,
                        %(data-say="#{PREFIX}/l/#{@lid}/say")
    end

    def test_a_browser_signed_out_is_sent_to_the_prefixed_sign_in
        @app = mounted
        https "#{PREFIX}/", :get, nil, html: true

        assert_equal 302, last_response.status
        assert_equal "#{PREFIX}/sign-in", last_response.headers["Location"]
    end

    def test_a_path_outside_the_prefix_is_not_served
        @app = mounted
        https "/health"

        assert_equal 404, last_response.status
    end

    def test_without_a_prefix_nothing_is_rewritten
        app = LedgerViewer::Web.configured(@config, journal: @journal).new

        assert_same app, LedgerViewer::Mount.at("", app)
    end

    def test_a_caller_behind_the_trusted_proxy_is_who_it_names
        @app = mounted(lan: ["192.0.2.0/24"], proxies: [PROXY])
        https "#{PREFIX}/l/#{@lid}", :get, nil, through("198.51.100.9")

        assert_equal 401, last_response.status
        https "#{PREFIX}/l/#{@lid}", :get, nil, through("192.0.2.9")

        assert_predicate last_response, :ok?
    end

    def test_an_untrusted_proxy_inside_the_lan_admits_whom_it_forwards
        @app = mounted(lan: ["192.0.2.0/24"])
        https "#{PREFIX}/l/#{@lid}", :get, nil, through("198.51.100.9")

        assert_predicate last_response, :ok?
    end

    # What rork-like proxies send: the caller, the scheme and the name
    # the browser asked for, which Rack takes as the request's host.
    def named(host)
        { "REMOTE_ADDR" => PROXY,
          "HTTP_FORWARDED" => "for=192.0.2.9;proto=https;host=#{host}" }
    end

    def test_the_host_the_proxy_names_is_served_when_it_is_the_origin
        @app = mounted(proxies: [PROXY], origin: "https://home.example")
        https "#{PREFIX}/health", :get, nil, named("home.example")

        assert_predicate last_response, :ok?
    end

    def test_another_host_the_proxy_names_is_refused
        @app = mounted(proxies: [PROXY], origin: "https://home.example")
        https "#{PREFIX}/health", :get, nil, named("evil.example")

        assert_equal 403, last_response.status
    end

    def test_a_form_from_the_configured_origin_is_taken
        config = Fixture.config(@dir, origin: "https://home.example")
        @app = LedgerViewer::Web.configured(config, journal: @journal).new
        sign_in
        say([%w[ref], %w[text x]],
            headers: { "HTTP_ORIGIN" => "https://home.example" })

        assert_equal 303, last_response.status
        say([%w[ref], %w[text y]],
            headers: { "HTTP_ORIGIN" => "https://other.example" })

        assert_equal 403, last_response.status
    end
end
