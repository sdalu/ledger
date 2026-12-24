# frozen_string_literal: true

require "json"
require "time"

require_relative "helper"

# `user-ask --read`: reading an answer is the user's, by the viewer's
# read entry (`--take`) or by their explicit word found in this
# session's transcript; never the session's own say-so. Each test
# writes its own transcript.
class UserAskReadTest < CommandCase
    SESSION = "0000-user-ask-read-test"

    def setup
        @session = ENV.fetch("CLAUDE_CODE_SESSION_ID", nil)
        ENV["CLAUDE_CODE_SESSION_ID"] = SESSION
        super
        ok("user-ask", BETA, "Where is the file?", "--quote", "where is it",
           "--under", "G1")
        ok("user-ask", BETA, "U1", "--answer", "In the tree.")
    end

    def teardown
        super
        ENV["CLAUDE_CODE_SESSION_ID"] = @session
    end

    def transcript(*messages)
        path = File.join(ENV.fetch("CLAUDE_CONFIG_DIR"), "projects",
                         Dir.pwd.gsub(/[^A-Za-z0-9]/, "-"), "#{SESSION}.jsonl")
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, messages.map { JSON.generate(human(it)) }.join("\n"))
    end

    def human(text)
        { type: "user", timestamp: (Time.now.utc + 60).iso8601(3),
          origin: { kind: "human" },
          message: { role: "user", content: text } }
    end

    def entry(ref: "U1", **fields)
        Ledger::Inbox.append(@journal, BETA,
                             [{ "ref" => ref, "text" => "", **fields }],
                             actor: "viewer:anna").first
    end

    def row = db[:asks].first

    def threads_rows
        db[:outcomes].where(rule: %w[asks.read-page asks.read-word])
                     .select_map(%i[rule ref detail])
    end

    def test_the_viewers_read_entry_marks_it_read_and_is_taken
        id = entry(read: true)
        out = ok("user-ask", BETA, "U1", "--read", "--take", id)

        assert_includes out, "U1 Where is the file? — read"
        assert_includes out, "taken: #{id}; pending: none"
        assert_equal %w[read page], row.values_at(:state, :read_by)
        refute_nil row[:read_at]
        assert_equal [last_event[:id]],
                     db[:inbox_entries].select_map(:taken_id)
    end

    def test_the_read_row_holds_the_milliseconds_since_the_answer
        ok("user-ask", BETA, "U1", "--read", "--take", entry(read: true))
        rule, ref, detail = threads_rows.first

        assert_equal "asks.read-page", rule
        assert_nil ref
        assert_equal row[:read_at] - row[:answered_at], Integer(detail)
    end

    def test_neither_a_take_nor_a_word_is_refused
        assert_refused("user-ask", BETA, "U1", "--read",
                       "reading is the user's: give the viewer's read entry")
        assert_equal "answered", row[:state]
    end

    def test_both_a_take_and_a_word_are_refused
        assert_refused("user-ask", BETA, "U1", "--read", "--take",
                       entry(read: true), "--word", "read U1",
                       "two ways to give the word: one")
    end

    def test_an_entry_that_is_not_a_read_entry_of_this_ask_is_refused
        note = entry(ref: "U1", text: "hmm")
        assert_refused("user-ask", BETA, "U1", "--read", "--take", note,
                       "is no read entry of U1")
    end

    def test_an_entry_taken_before_is_refused
        id = entry(read: true)
        ok("take", BETA, id)
        assert_refused("user-ask", BETA, "U1", "--read", "--take", id,
                       "#{id} was already taken")
    end

    def test_an_ask_not_answered_cannot_be_read
        ok("user-ask", BETA, "Second one?", "--quote", "q")
        assert_refused("user-ask", BETA, "U2", "--read", "--take",
                       entry(ref: "U2", read: true),
                       "U2 is asked, so it cannot be read")
    end

    def test_the_users_word_in_the_transcript_marks_it_read
        transcript("fine, read U1")
        out = ok("user-ask", BETA, "U1", "--read", "--word", "Read  U1")

        assert_includes out, "U1 Where is the file? — read"
        assert_equal %w[read word], row.values_at(:state, :read_by)
        assert_equal "asks.read-word", threads_rows.first.first
    end

    def test_a_word_not_in_the_transcript_is_refused
        transcript("something else entirely")
        assert_refused("user-ask", BETA, "U1", "--read", "--word", "read U1",
                       "the word is in no message of the user's")
        assert_equal "answered", row[:state]
    end

    def test_a_word_with_no_transcript_found_is_warned_of
        _, _, err = cli("user-ask", BETA, "U1", "--read", "--word", "read U1")

        assert_includes err, "no transcript of this session found"
        assert_equal "read", row[:state]
    end

    def test_take_and_word_are_for_reading_only
        assert_refused("user-ask", BETA, "U1", "--acted", "--word", "x",
                       "--take and --word are for --read")
    end
end
