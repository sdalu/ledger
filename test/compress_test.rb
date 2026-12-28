# frozen_string_literal: true

require "zlib"

require "test_helper"
require_relative "support/asset_urls"
require_relative "support/ledger_fixture"

# What is sent compressed to a client that accepts gzip: the pages, the
# files and JSON; and never the event stream.
class CompressTest < ViewerTest
    include AssetUrls
    include LedgerFixture

    def setup
        super
        compressing
    end

    def test_a_page_is_compressed
        sign_in
        compressed "/"

        assert_equal "gzip", last_response.headers["Content-Encoding"]
        assert_includes Zlib.gunzip(last_response.body), "<!doctype html>"
    end

    def test_a_body_in_pieces_is_sent_as_one_with_its_length
        headers, chunks = in_pieces

        assert_equal 1, chunks.size
        assert_equal chunks.first.bytesize.to_s, headers["content-length"]
        assert_equal "<p>a</p>", Zlib.gunzip(chunks.first)
    end

    def test_a_compressed_body_varies_on_the_encoding
        headers, = in_pieces

        assert_equal "Accept-Encoding", headers["vary"]
    end

    def test_a_file_is_compressed_and_still_kept_for_good
        sign_in
        compressed index_link("viewer", "js")

        assert_equal "gzip", last_response.headers["Content-Encoding"]
        assert_equal KEPT, last_response.headers["Cache-Control"]
        assert_includes Zlib.gunzip(last_response.body), "const ROOT"
    end

    def test_json_is_compressed
        json = ->(_) { [200, { "content-type" => "application/json" }, ["{}"]] }
        env = Rack::MockRequest.env_for("/", "HTTP_ACCEPT_ENCODING" => "gzip")
        _, headers, = LedgerViewer::Compress.wrap(json).call(env)

        assert_equal "gzip", headers["content-encoding"]
    end

    def test_without_the_header_nothing_is_compressed
        sign_in
        https "/"

        assert_nil last_response.headers["Content-Encoding"]
    end

    def test_the_event_stream_is_never_compressed
        sign_in
        status, headers, body = stream("/events?since=old")
        first = body.to_enum.first

        assert_equal 200, status
        assert_equal "text/event-stream", headers["Content-Type"]
        assert_nil headers["Content-Encoding"]
        assert_equal ": open\n\n", first
    end

    private

    # [headers, the body's chunks] of a page written in three pieces, sent
    # through Compress to a client that accepts gzip.
    def in_pieces
        page = lambda do |_|
            [200, { "content-type" => "text/html" }, %w[<p> a </p>]]
        end
        env = Rack::MockRequest.env_for("/", "HTTP_ACCEPT_ENCODING" => "gzip")
        _, headers, body = LedgerViewer::Compress.wrap(page).call(env)
        [headers, body.enum_for(:each).to_a]
    end

    def stream(path)
        jar = rack_mock_session.cookie_jar.to_hash
        cookie = jar.map { |name, value| "#{name}=#{value}" }.join("; ")
        app.call(Rack::MockRequest.env_for(
                     path, Fixture::HOST.merge(
                               "HTTP_COOKIE" => cookie,
                               "HTTP_ACCEPT" => "text/event-stream",
                               "HTTP_ACCEPT_ENCODING" => "gzip"
                           )
                 ))
    end
end
