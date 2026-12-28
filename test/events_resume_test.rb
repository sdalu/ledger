# frozen_string_literal: true

require "test_helper"
require_relative "support/event_streams"
require_relative "support/ledger_fixture"

# A client that reconnects sends the id of the last event it had
# (Last-Event-ID): what came after is sent, or one reset when that cannot
# be told.
class EventsResumeTest < ViewerTest
    include EventStreams
    include LedgerFixture

    def test_a_reconnecting_client_is_sent_what_it_missed
        sign_in
        watcher = moved_once
        body = stream("/events", "HTTP_LAST_EVENT_ID" => before(watcher))[2]
        _, name, data = fields(take(body, 2)[1])

        assert_equal ["ledger", @lid], [name, data["ledger"]]
    end

    def test_a_client_that_has_it_all_is_sent_nothing
        sign_in
        watcher = moved_once
        _, owed = watcher.subscribe(resume: last_id(watcher))

        assert_empty owed
    end

    def test_an_id_that_cannot_be_resumed_is_told_to_reset
        sign_in
        %w[nowhere-1 9].each do |id|
            body = stream("/events", "HTTP_LAST_EVENT_ID" => id)[2]

            assert_equal "reset", fields(take(body, 2)[1])[1], id
        end
    end

    private

    # The watcher, started, and a ledger that moved since.
    def moved_once
        watcher = app.settings.watcher
        watcher.entries
        Ledger::Write.run(@journal, @ledger, "touch", []) { nil }
        watcher.tick
        watcher
    end

    # The id of the last event: the one a reset carries.
    def last_id(watcher) = watcher.subscribe(since: "old").last.first.id

    # The id of the event before the last.
    def before(watcher)
        boot, count = last_id(watcher).split("-")
        "#{boot}-#{count.to_i - 1}"
    end
end
