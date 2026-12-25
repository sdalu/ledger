# frozen_string_literal: true

require_relative "helper"
require "ledger/delegates"
require_relative "../support/counted_calls"

# The session files read as a viewer reads them, many times a second: a
# file is read again only when it changed, and every change still shows.
class DelegatesKeptTest < JournalTest
    include CountedCalls

    Delegates = Ledger::Delegates
    NOW = 1_800_000_000_000

    def bind(session = "s1", agent: "a1", ref: "P1", at: NOW)
        Delegates.append(session, "B", at, agent, ADDRESS, ref, "[]",
                         journal: @journal.path)
    end

    def call(session = "s1", agent: "a1", at: NOW + 1000, tool: "Edit")
        Delegates.append(session, "C", at, agent, "pre", tool, "",
                         journal: @journal.path)
    end

    def read = Delegates.read(@journal.path)

    def test_a_file_unchanged_is_not_read_again
        bind
        call
        first = read
        again = nil
        reads = calls_of(File, :readlines) { again = read }

        assert_equal first, again
        assert_equal 0, reads
    end

    def test_a_line_appended_shows
        bind
        call(at: NOW + 1000)
        read
        call(at: NOW + 2000, tool: "Bash")

        seen = read.fetch([ADDRESS, "P1"])

        assert_equal [NOW + 2000, "Bash"], [seen.last_call_at, seen.last_tool]
    end

    def test_a_new_session_file_shows
        bind
        read
        bind("s2", agent: "a2", ref: "P2")

        assert_equal [[ADDRESS, "P1"], [ADDRESS, "P2"]], read.keys.sort
    end

    def test_a_file_untouched_for_a_week_is_left_out
        bind
        read
        old = Time.now - Delegates::STALE - 60
        File.utime(old, old, Delegates.file("s1", @journal.path))

        assert_empty read
    end

    def test_what_is_read_is_not_to_be_written_into
        bind

        assert_predicate read, :frozen?
    end

    def test_the_lines_of_a_session_follow_its_file
        bind
        Delegates.lines("s1", journal: @journal.path)
        call(tool: "Grep")

        assert_equal "Grep",
                     Delegates.lines("s1", journal: @journal.path).last[4]
    end

    def test_the_lines_of_a_session_without_a_file_are_none
        assert_empty Delegates.lines("nobody", journal: @journal.path)
    end

    def test_a_file_removed_is_forgotten
        bind
        Delegates.lines("s1", journal: @journal.path)
        FileUtils.rm_f(Delegates.file("s1", @journal.path))

        assert_empty Delegates.lines("s1", journal: @journal.path)
        assert_empty read
    end
end
