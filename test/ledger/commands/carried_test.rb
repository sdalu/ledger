# frozen_string_literal: true

require "json"

require_relative "helper"
require_relative "../carried_world"

# `word --carried-by SESSION --message ID`: a word the user typed to
# another session, read from that session's transcript, filed only when
# every condition holds. Each test writes the two transcripts it needs
# (CarriedWorld) and breaks one condition.
class CarriedCase < CommandCase
    include CarriedWorld

    OWN = "own-session-0001"

    def own_session = OWN
    def sessions = db[:sessions]

    def setup
        @session = ENV.fetch("CLAUDE_CODE_SESSION_ID", nil)
        ENV["CLAUDE_CODE_SESSION_ID"] = OWN
        super
        ok("piece", BETA, "new", "--title", "Ship the parser", "--route",
           "haiku, effort: low", "--problem", "it waits", "--risk",
           "4/10 — a bad push", "--awaits",
           "start, other (the shots)", "--scope",
           "start = begin it | other = look at them")
    end

    def teardown
        super
        ENV["CLAUDE_CODE_SESSION_ID"] = @session
    end

    # `word BETA P1 --word WORD` carried by the session and message.
    def carry(word = "start", by: CARRIER, message: MESSAGE)
        ["word", BETA, "P1", "--word", word, "--carried-by", by,
         "--message", message]
    end

    def series(words = "commit", by: CARRIER, message: MESSAGE)
        ["word", BETA, "--series", "P1 P2", "--word", words, "--carried-by",
         by, "--message", message]
    end

    # An entry the viewer sent SECONDS from now.
    def viewer_entry(text, seconds)
        at = (Time.now + seconds).strftime("%F %T")
        Ledger::Write.run(@journal, BETA, "inbox", []) do |change|
            change.insert(:inbox_entries, n: 1, ref: nil, at:,
                                          payload: JSON.generate(text:))
        end
    end

    def second_piece
        ok("piece", BETA, "new", "--title", "Ship the lexer", "--route",
           "haiku, effort: low", "--problem", "it waits", "--risk",
           "4/10 — a bad push", "--awaits", "start")
    end

    def outcomes(event)
        db[:outcomes].where(rule: "words.#{event}").order(:id)
                     .select_map(%i[ref detail])
    end

    # The refusal of the command with the world given, the condition
    # named in the words, and one `carried-refused` row for it.
    def refused(condition, *argv, **given)
        world(**given)
        assert_refused(*argv, "carried word refused, condition #{condition}")
        assert_equal 1, outcomes("carried-refused").size
        outcomes("carried-refused").first.last
    end
end

# The word is filed when the conditions hold.
class CarriedAcceptedTest < CarriedCase
    def test_a_carried_word_is_filed_with_its_carrier
        world
        out = ok(*carry)

        assert_includes out, "P1: \"start\" (carried by #{CARRIER}, " \
                             "message #{MESSAGE}, "
        assert_includes out, @carrier_path
        assert_equal ["other"], db[:piece_awaits].select_map(:word)
        assert_equal %w[led_to X P],
                     db[:links].first.values_at(:kind, :from_kind, :to_kind)
    end

    def test_it_is_a_words_carried_outcome
        world
        ok(*carry)

        ref, detail = outcomes("carried").first

        assert_equal "P1", ref
        assert_includes detail, "carried by #{CARRIER}, message #{MESSAGE}, "
        assert_empty outcomes("carried-refused")
    end

    def test_a_revoked_grant_given_again_stands
        world(grants: [grant(10), revoke(20), grant(30)])
        ok(*carry)
    end

    def test_the_repository_name_addresses_it_too
        world(words: [word("Beta: start P1")])
        ok(*carry)
    end

    def test_a_message_typed_during_a_turn_counts
        queued = { type: "attachment", timestamp: stamp(60), uuid: MESSAGE,
                   attachment: { type: "queued_command", humanTurn: true,
                                 prompt: "Ledger: start P1",
                                 origin: { kind: "human" } } }
        world(words: [queued])
        ok(*carry)
    end

    def test_a_viewer_entry_grants_a_carrier
        world(grants: [])
        viewer_entry("@Skills carry my word", 10)
        ok(*carry)
    end

    def test_a_carried_series_is_filed_with_the_message_as_its_quote
        second_piece
        world(words: [word("Ledger: commit P1 P2, push")])
        ok(*series("commit,push"))

        quote = db[:series_words].select_map(:quote).uniq.first

        assert_includes quote,
                        "Ledger: commit P1 P2, push; carried by #{CARRIER}"
        assert_equal %w[P1 P2], outcomes("carried").map(&:first)
    end
end

# 1 grant.
class CarriedGrantTest < CarriedCase
    def test_no_grant
        why = refused("1 grant", *carry, grants: [typed("carry on", 10)])

        assert_includes why, "no message of the user's"
    end

    def test_no_grant_in_a_message_the_user_did_not_type
        said = typed("@Skills carry my word", 10, origin: { kind: "peer" })
        refused("1 grant", *carry, grants: [said])
    end

    def test_a_revoked_grant
        why = refused("1 grant", *carry, grants: [grant(10), revoke(20)])

        assert_includes why, "@skills was revoked"
    end

    def test_a_grant_newer_than_the_word
        why = refused("1 grant", *carry, grants: [grant(70)])

        assert_includes why, "not older than the word"
    end

    def test_a_grant_of_another_name
        why = refused("6 carrier", *carry,
                      grants: [typed("@Docs carry my word", 10)])

        assert_includes why, "no peer message of docs"
    end
end

# 6 carrier, and 8 fail closed on the sessions table.
class CarriedCarrierTest < CarriedCase
    def test_an_unknown_socket
        why = refused("6 carrier", *carry, row: false)

        assert_includes why, "no sessions row holds the socket"
    end

    def test_a_carrier_that_wrote_after_relaying_is_accepted
        world(row: false)
        register(5000)
        ok(*carry)
    end

    # Two rows on one socket (a pid reused), each with a transcript of
    # its own in its own project directory.
    def two_rows(older_words:, carrier_words:)
        world(row: false, words: carrier_words)
        register(-9000, session: "older-session", cwd: "/work/older")
        register(-5000)
        transcript_of("older-session", project_dir("/work/older"),
                      older_words)
    end

    def test_a_reused_socket_resolves_by_the_transcript_holding_the_word
        two_rows(older_words: [typed("other", 5)], carrier_words: [word])
        ok(*carry)
    end

    def test_a_reused_socket_with_the_word_in_both_transcripts_is_ambiguous
        two_rows(older_words: [word], carrier_words: [word])
        assert_refused(*carry, "2 sessions share the socket")
    end

    def test_a_reused_socket_with_the_word_in_neither_is_ambiguous
        two_rows(older_words: [typed("x", 5)], carrier_words: [typed("y", 5)])
        assert_refused(*carry, "0 transcripts hold")
    end

    def test_a_socket_another_session_held
        world(row: false)
        register(session: "another-session")
        assert_refused(*carry, "come from another session than #{CARRIER}")
    end

    def test_a_session_id_the_name_does_not_resolve_to
        world
        assert_refused(*carry(by: "another-session"),
                       "come from another session than another-session")
    end

    def test_the_transcript_in_two_project_directories_is_ambiguous
        world
        transcript_of(CARRIER, "-elsewhere", [word])
        assert_refused(*carry, "is in more than one project directory")
    end

    def test_a_missing_transcript
        world
        File.delete(@carrier_path)
        assert_refused(*carry, "no #{CARRIER}.jsonl in the project directory")
    end
end

# 2 source and 8 fail closed on the carrier's transcript.
class CarriedSourceTest < CarriedCase
    def test_an_unknown_message_id
        why = refused("2 source", *carry(message: "nope"))

        assert_includes why, "no record nope"
    end

    def test_a_duplicated_message_id
        twice = [word, word("Ledger: start P1", 61)]
        why = refused("2 source", *carry, words: twice)

        assert_includes why, "2 records"
    end

    def test_an_unreadable_line_holding_the_id
        world
        File.write(@carrier_path, "{ not json #{MESSAGE}\n")
        assert_refused(*carry, "condition 8 fail closed")
    end

    def test_the_relayed_message_id_is_not_a_key
        world(words: [word, typed("Ledger: start P1", 61, uuid: "u-2")])
        assert_refused(*carry(message: "m-1"), "no record m-1")
    end
end

# 3 typed: only what the user typed, in the main thread.
class CarriedTypedTest < CarriedCase
    def untyped(why, **marks)
        text = refused("3 typed", *carry, words: [word(**marks)])

        assert_includes text, why
    end

    def test_hook_text
        untyped("a hook or reminder injection", isMeta: true)
    end

    def test_a_peer_message
        untyped("a peer message delivered on a socket",
                origin: { kind: "peer", from: "uds:/x.sock" })
    end

    def test_a_tool_result
        result = { role: "user", content: [{ type: "tool_result",
                                             content: "Ledger: start P1" }] }
        untyped("a tool result", message: result)
    end

    def test_a_subagent_thread
        untyped("a subagent thread", isSidechain: true)
    end

    def test_a_compaction_summary
        untyped("a compaction summary", isCompactSummary: true)
    end

    def test_a_record_without_an_origin
        untyped("of origin nil", origin: nil)
    end

    def test_a_task_notification
        untyped("of origin \"task-notification\"",
                origin: { kind: "task-notification" })
    end

    def test_a_queued_attachment_of_another_origin
        queued = { type: "attachment", timestamp: stamp(60), uuid: MESSAGE,
                   attachment: { type: "queued_command", humanTurn: true,
                                 prompt: "Ledger: start P1",
                                 origin: { kind: "peer" } } }
        text = refused("3 typed", *carry, words: [queued])

        assert_includes text, "a peer message"
    end
end

# 4 addressed, 5 newer and consumed once.
class CarriedAddressedTest < CarriedCase
    def test_a_bare_word_is_not_addressed
        why = refused("4 addressed", *carry, words: [word("start P1")])

        assert_includes why, "the ledger (ledger or beta)"
    end

    def test_a_word_naming_no_piece
        why = refused("4 addressed", *carry, words: [word("Ledger: start")])

        assert_includes why, "P1"
    end

    def test_a_word_naming_another_piece
        refused("4 addressed", *carry, words: [word("Ledger: start P2")])
    end

    def test_a_word_not_naming_the_word_filed
        why = refused("4 addressed", *carry("other (the shots)"),
                      words: [word("Ledger: start P1")])

        assert_includes why, "other (the shots)"
    end

    def test_a_word_older_than_the_await
        old = word("Ledger: start P1", -3600)
        why = refused("5 newer than the await", *carry,
                      grants: [grant(-7200)], words: [old])

        assert_includes why, "not newer than the await of P1"
    end

    def test_a_message_is_consumed_once_for_a_piece
        world(words: [word("Ledger: start other (the shots) P1")])
        ok(*carry)
        assert_refused(*carry("other (the shots)"), "condition 5 consumed once")
        assert_includes outcomes("carried-refused").first.last,
                        "already consumed for P1"
    end

    def test_a_message_is_consumed_once_for_a_series_piece
        second_piece
        world(words: [word("Ledger: commit P1 P2")])
        ok(*series)
        assert_refused(*series, "condition 5 consumed once")
    end
end

# The flags of the command.
class CarriedUsageTest < CarriedCase
    def test_both_flags_go_together
        assert_refused("word", BETA, "P1", "--word", "start", "--carried-by",
                       CARRIER, "--message is required")
        assert_refused("word", BETA, "P1", "--word", "start", "--message",
                       MESSAGE, "--carried-by is required")
    end

    def test_it_is_no_second_source_beside_take
        world
        assert_refused(*carry, "--take", "N1",
                       "two sources of the word")
    end

    def test_a_series_quote_is_the_message
        world
        assert_refused(*series, "--quote", "x", "--quote is the user's message")
    end

    def test_nothing_is_recorded_for_a_dry_run
        world
        ok(*carry, "--dry-run")

        assert_empty outcomes("carried")
    end
end
