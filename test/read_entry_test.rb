# frozen_string_literal: true

require "test_helper"
require_relative "support/asks_fixture"
require_relative "support/threads_page"

# The viewer's "mark read" on an answer: a `read` entry on the ask, no
# text, filed in the inbox as any send is, never a change to the ask; one
# only for an answer filed and not read, once until a session files it.
class ReadEntryTest < ViewerTest
    include ThreadsPageSupport

    def setup
        super
        AsksFixture.build(@journal, @ledger)
        @signed = sign_in
        @before = @journal.db[:asks].order(:id).all
        @filed = entries.length
    end

    # The entries these tests sent, after the fixture's own.
    def sent = entries.drop(@filed)

    def test_a_mark_read_is_filed_as_a_read_entry_by_the_viewer
        say([%w[ref U1]])

        assert_equal 303, last_response.status
        entry = sent.last
        assert_equal ["U1", true, ""], entry.values_at("ref", "read", "text")
        assert_match(/\Aviewer:/, actors.last)
    end

    def test_a_mark_made_is_recorded_as_a_page_event_once_filed
        say([%w[ref U1]])

        assert_equal [["page.mark-made", nil, "ref U1; read"]], marks
    end

    def test_a_refused_mark_records_nothing
        say([%w[ref U4]])

        assert_empty marks
    end

    def marks
        @journal.db[:outcomes].where(rule: "page.mark-made")
                .select_map(%i[rule ref detail])
    end

    def test_the_ask_itself_is_not_changed
        say([%w[ref U1]])

        assert_equal @before, @journal.db[:asks].order(:id).all
    end

    def test_the_session_sees_it_as_an_answer_read
        say([%w[ref U1]])
        shown = Ledger::Hooks::Entry.show(inbox_rows.last)

        assert_includes shown, "answer U1 marked read: ledger user-ask PATH " \
                               "U1 --read --take N<n>"
    end

    def test_the_inbox_page_names_it
        say([%w[ref U3]])
        https "/l/#{@lid}/cards"

        assert_includes last_response.body, "answer U3 marked read"
        refute_includes last_response.body, "malformed line"
    end

    def test_a_second_mark_waits_for_the_first_to_be_filed
        say([%w[ref U1]])
        say([%w[ref U1]])

        assert_equal 409, last_response.status
        assert_includes last_response.body, "already marked read"
        assert_equal 1, sent.length
    end

    def test_an_ask_without_an_answer_cannot_be_marked
        say([%w[ref U4]])

        assert_equal 409, last_response.status
        assert_includes last_response.body, "has no unread answer"
        assert_empty sent
    end

    def test_an_answer_already_read_cannot_be_marked
        say([%w[ref U2]])

        assert_equal 409, last_response.status
        assert_empty sent
    end

    def test_an_ask_that_is_not_there_is_refused
        say([%w[ref U99]])

        assert_equal 409, last_response.status
        assert_includes last_response.body, "U99 is no ask of this ledger"
        assert_empty sent
    end
end
