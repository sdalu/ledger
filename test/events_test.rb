# frozen_string_literal: true

require "socket"

require "test_helper"
require_relative "support/event_streams"
require_relative "support/ledger_fixture"

# The live updates: the stamp a page polls, and the stream that tells it
# which ledgers moved.
class EventsTest < ViewerTest
    include EventStreams
    include LedgerFixture

    FACT = ["the spec says so — https://x.org/s"].freeze

    def test_the_stamp_is_the_pages
        sign_in
        https "/"
        page = last_response.body[/data-stamp="(\h+)"/, 1]
        https "/stamp"
        headers = last_response.headers

        assert_equal page, last_response.body
        assert_equal "no-store", headers["Cache-Control"]
        assert_includes headers["Content-Type"], "text/plain"
    end

    def test_the_stamp_and_the_stream_are_behind_the_gate
        ["/stamp", "/events"].each do |path|
            https path

            assert_equal 401, last_response.status, path
        end
    end

    def test_a_page_whose_stamp_is_not_current_is_told_to_reset
        sign_in
        status, headers, body = stream("/events?since=old")
        chunks = take(body, 2)

        assert_equal 200, status
        assert_equal "text/event-stream", headers["Content-Type"]
        assert_equal "no-store", headers["Cache-Control"]
        assert_equal ": open\n\n", chunks[0]
        assert_match(/\Aid: \S+-0\nevent: reset\ndata: \{\}\n\n\z/, chunks[1])
    end

    def test_a_ledger_that_moves_is_named_with_its_version_and_items
        data = moved_event { ledger("fact", *FACT) }[2]

        assert_equal [@lid, ["F1"]], data.values_at("ledger", "changed")
        entry = app.settings.ledgers.find(@lid)
        assert_equal entry.version, data["version"]
        assert_equal LedgerViewer::Render::Stamp.of([entry]), data["stamp"]
    end

    def test_an_event_has_the_id_of_its_place_in_the_log
        id, name, = moved_event { ledger("fact", *FACT) }

        assert_equal "ledger", name
        assert_match(/\A\S+-1\z/, id)
    end

    def test_a_ledgers_own_stamp_says_nothing_until_it_moves
        sign_in
        https "/stamp?lid=#{@lid}"
        _, _, body = stream("/events?since=#{last_response.body}&lid=#{@lid}")
        chunks = take(body, 2) do
            Ledger::Write.run(@journal, @ledger, "touch", []) { nil }
        end

        assert_equal @lid, fields(chunks[1])[2]["ledger"]
    end

    def test_an_idle_stream_sends_a_comment_every_quiet_period
        chunks = []
        LedgerViewer::Events.new(app.settings.watcher, quiet: 0.01).each do |c|
            chunks << c
            break if chunks.length == 3
        end

        assert_equal [": open\n\n", ":\n\n", ":\n\n"], chunks
    end

    def test_a_stream_ends_when_its_client_goes
        client, server = UNIXSocket.pair
        events = LedgerViewer::Events.new(app.settings.watcher, quiet: 5,
                                                                socket: server)
        thread = Thread.new { events.each { |_| nil } }
        client.close

        assert thread.join(2), "the stream outlived its client"
    end

    private

    # The fields of the first event the stream sends after WRITE is made.
    def moved_event(&)
        sign_in
        https "/stamp"
        _, _, body = stream("/events?since=#{last_response.body}")
        fields(take(body, 2, &)[1])
    end
end
