# frozen_string_literal: true

require "json"
require "time"

require_relative "helper"
require_relative "../carried_world"

# `allow PATH ACTIONS [--until DATE]` and `allow PATH --revoke`: the
# standing grant (Ledger::Grant), one row a new grant replaces and a revoke
# deletes, filed only from the user's words: a message of theirs in this
# session's transcript after the last grant change, a viewer entry, or a
# word another session carried.
class AllowCase < CommandCase
    include CarriedWorld

    SESSION = "0000-allow-test"

    def setup
        @session = ENV.fetch("CLAUDE_CODE_SESSION_ID", nil)
        ENV["CLAUDE_CODE_SESSION_ID"] = SESSION
        super
    end

    def teardown
        super
        ENV["CLAUDE_CODE_SESSION_ID"] = @session
    end

    def own_session = SESSION
    def sessions = db[:sessions]

    # The transcript of this session holding RECORDS.
    def transcript(*records)
        transcript_of(SESSION, Dir.pwd.gsub(/[^A-Za-z0-9]/, "-"), records)
    end

    # A message the user typed SECONDS from now.
    def human(text, seconds = 60) = typed(text, seconds)

    def grants = db[:grants].select_map(%i[actions until_date])

    def entry(payload, n: 1)
        Ledger::Write.run(@journal, BETA, "inbox", []) do |change|
            change.insert(:inbox_entries, n:, at: "2026-11-20 10:00:00",
                                          ref: nil,
                                          payload: JSON.generate(payload))
        end
    end

    def allowed(text = "allow commit, push, merge")
        transcript(human(text))
        ok("allow", BETA, "commit,push,merge")
    end

    def status = ok("status", BETA)
end

# What the command files, replaces and shows.
class AllowFilingTest < AllowCase
    def test_a_grant_is_one_row_and_the_status_line_names_it
        transcript(human("allow commit, push and merge"))
        out = ok("allow", BETA, "commit,push,merge")

        assert_equal [["commit,push,merge", nil]], grants
        assert_includes out, "allowed: commit, push, merge"
        assert_includes out, "auto: commit, push, merge"
        assert_includes status, "auto: commit, push, merge"
    end

    def test_the_actions_are_kept_once_in_their_order
        transcript(human("push and commit"))
        ok("allow", BETA, "push commit push")

        assert_equal [["commit,push", nil]], grants
    end

    def test_until_ends_the_grant_at_that_dates_end
        transcript(human("allow commit until the new year"))
        ok("allow", BETA, "commit", "--until", "2999-12-31")

        assert_equal [%w[commit 2999-12-31]], grants
        assert_includes status, "auto: commit until 2999-12-31"
    end

    def test_a_grant_whose_last_day_is_today_still_holds_and_one_before_is_gone
        transcript(human("allow commit"))
        today = Time.now.strftime("%F")
        ok("allow", BETA, "commit", "--until", today)

        assert_includes status, "auto: commit until #{today}"
        db[:grants].update(until_date: "2020-01-01")

        refute_includes status, "auto:"
    end

    def test_a_past_or_malformed_date_is_refused
        transcript(human("allow commit"))
        assert_refused("allow", BETA, "commit", "--until", "2020-01-01",
                       "already past")
        assert_refused("allow", BETA, "commit", "--until", "tomorrow",
                       "YYYY-MM-DD")
        assert_refused("allow", BETA, "commit", "--until", "2999-02-31",
                       "YYYY-MM-DD")
    end

    def test_a_new_grant_replaces_the_old_one
        allowed
        transcript(human("only push now", 120))
        ok("allow", BETA, "push")

        assert_equal [["push", nil]], grants
    end

    def test_what_a_grant_never_covers_is_refused
        transcript(human("allow rebase"))
        %w[rebase reset tag branch-delete commit,rebase].each do |word|
            assert_refused("allow", BETA, word, "covers commit, push and merge")
        end
        assert_empty grants
    end

    def test_no_action_is_refused
        transcript(human("allow"))
        assert_refused("allow", BETA, "name the actions")
    end

    def test_a_grant_is_in_json_v1
        allowed
        doc = JSON.parse(ok("show", BETA, "--json"))

        assert_equal({ "actions" => %w[commit push merge], "until" => nil },
                     doc["grant"])
    end

    def test_it_is_undone_like_any_write
        allowed
        ok("undo", BETA)

        assert_empty grants
    end
end

# Only the user's words file or end a grant.
class AllowWordsTest < AllowCase
    def test_a_grant_is_refused_without_a_message_of_the_users
        transcript

        assert_refused("allow", BETA, "commit,push",
                       "no message of the user's in this session's " \
                       "transcript")
        assert_empty grants
    end

    def test_a_message_older_than_the_last_grant_change_does_not_count
        transcript(human("allow commit", -3600))
        ok("allow", BETA, "commit")

        assert_refused("allow", BETA, "push", "the word is theirs to give")
    end

    def test_a_relayed_message_does_not_count
        transcript({ type: "user", timestamp: stamp(60),
                     message: { role: "user", content: "allow commit" },
                     origin: { kind: "peer", from: "lane" } })
        assert_refused("allow", BETA, "commit", "the word is theirs to give")
        assert_empty grants
    end

    def test_a_viewer_entry_is_the_proof
        transcript(human("old", -3600))
        entry({ text: "you may commit, push and merge" })
        ok("allow", BETA, "commit,push,merge", "--take", "N1")

        assert_equal [["commit,push,merge", nil]], grants
        assert db[:inbox_entries].get(:taken_id)
    end

    def test_a_tree_action_entry_is_no_grant
        transcript(human("old", -3600))
        entry({ action: "revoke", item: "", text: "" })

        assert_refused("allow", BETA, "commit", "--take", "N1",
                       "carries no words to grant with")
    end

    def test_no_transcript_warns_and_files
        _code, _out, err = cli("allow", BETA, "commit")

        assert_includes err, "allow: warning: no transcript"
        assert_equal [["commit", nil]], grants
    end

    def test_a_carried_word_naming_the_ledger_and_each_action_files
        world(words: [word("Beta: allow commit, push, merge")],
              peers: [peer(40)])
        ok("allow", BETA, "commit,push,merge", "--carried-by", CARRIER,
           "--message", MESSAGE)

        assert_equal [["commit,push,merge", nil]], grants
        assert_equal 1, db[:outcomes].where(rule: "words.carried").count
    end

    def test_a_carried_word_missing_an_action_is_refused
        world(words: [word("Beta: allow commit, push")], peers: [peer(40)])

        assert_refused("allow", BETA, "commit,push,merge", "--carried-by",
                       CARRIER, "--message", MESSAGE,
                       "the word does not name merge")
        assert_empty grants
    end

    def test_a_carried_word_older_than_the_last_grant_change_is_refused
        ok("allow", BETA, "commit")
        world(words: [word("Beta: allow commit, push", -3600)],
              grants: [grant(-7200)], peers: [peer(-3500)])

        assert_refused("allow", BETA, "commit,push", "--carried-by", CARRIER,
                       "--message", MESSAGE, "condition 5")
    end
end

# The revoke: the user's words, a viewer entry, the Revoke the viewer sends.
class AllowRevokeTest < AllowCase
    def test_a_revoke_takes_the_grant_away
        allowed
        transcript(human("allow", -7200), human("stop that", 120))
        out = ok("allow", BETA, "--revoke")

        assert_empty grants
        assert_includes out, "revoked: commit, push, merge"
        refute_includes status, "auto:"
    end

    def test_a_revoke_without_the_users_words_is_refused
        allowed
        transcript(human("go on", -7200))

        assert_refused("allow", BETA, "--revoke", "the word is theirs to give")
        assert_equal 1, grants.size
    end

    def test_a_revoke_with_no_grant_is_refused
        transcript(human("stop"))
        assert_refused("allow", BETA, "--revoke", "no standing grant to revoke")
    end

    def test_the_viewers_revoke_entry_is_taken_by_the_command
        allowed
        entry({ action: "revoke", item: "", text: "" })
        out = ok("allow", BETA, "--revoke", "--take", "N1")

        assert_empty grants
        assert_includes out, "taken: N1"
    end

    def test_a_text_entry_revokes_too
        allowed
        entry({ text: "stop the grant" })
        ok("allow", BETA, "--revoke", "--take", "N1")

        assert_empty grants
    end

    def test_another_action_entry_is_no_revoke
        allowed
        entry({ action: "keep", item: "Z1", text: "x" })

        assert_refused("allow", BETA, "--revoke", "--take", "N1",
                       "is a keep action")
        assert_equal 1, grants.size
    end

    def test_a_carried_revoke_names_the_word_revoke
        ok("allow", BETA, "commit,push,merge")
        world(grants: [grant(-7200)], peers: [peer(40)],
              words: [word("Beta: revoke the grant")])
        ok("allow", BETA, "--revoke", "--carried-by", CARRIER, "--message",
           MESSAGE)

        assert_empty grants
    end

    def test_the_revoke_entry_is_a_known_action
        entry = { "action" => "revoke", "item" => "", "text" => "" }
        Ledger::InboxAction.check!(entry)

        assert_raises(Ledger::Refused) do
            Ledger::InboxAction.check!(entry.merge("item" => "P1"))
        end
        assert_includes Ledger::InboxActionShow.commands(entry, 7).first,
                        "allow PATH --revoke --take N7"
    end
end

# `allow --used`: a use of the grant filed by the hooks.
class AllowUsedTest < AllowCase
    def verified_piece(awaits)
        ok("piece", BETA, "new", "--title", "Land it", "--route",
           "sonnet, effort: low", "--status", "verified", "--verified-by",
           "me", "--evidence", "suite green", "--no-picture",
           "a wording change", "--problem", "not landed", "--risk",
           "2/10 — a small change", "--awaits", awaits)
    end

    def use_push
        verified_piece("push")
        allowed
        ok("allow", BETA, "--used", "push", "--pieces", "P1", "--refs",
           "abc1234,def5678")
    end

    def test_a_use_is_a_decision_by_me_noted_standing_grant
        use_push

        assert_equal ["me", "standing grant",
                      "standing grant: push P1 abc1234 def5678"],
                     db[:decisions].first.values_at(:by, :note, :body)
    end

    def test_a_use_is_led_to_its_piece_and_spends_its_await
        use_push
        link = db[:links].where(kind: "led_to").first

        assert_equal %w[X P], link.values_at(:from_kind, :to_kind)
        assert_empty db[:piece_awaits].all, "the push word is spent"
    end

    def test_a_use_needs_a_grant_that_covers_it
        verified_piece("push")
        assert_refused("allow", BETA, "--used", "push", "--pieces", "P1",
                       "--refs", "abc1234", "no standing grant that holds " \
                                            "covers push")
        transcript(human("only commit"))
        ok("allow", BETA, "commit")
        assert_refused("allow", BETA, "--used", "push", "--pieces", "P1",
                       "--refs", "abc1234", "covers push")
    end

    def test_a_use_is_on_verified_pieces_and_names_a_commit
        ok("piece", BETA, "new", "--title", "Not yet", "--route",
           "sonnet, effort: low", "--problem", "x", "--risk", "2/10 — a redo",
           "--no-picture", "a wording change")
        allowed
        assert_refused("allow", BETA, "--used", "push", "--pieces", "P1",
                       "--refs", "abc1234", "a grant is used on verified")
        assert_refused("allow", BETA, "--used", "push", "--refs", "",
                       "names no commit")
    end

    def test_a_decision_of_a_use_is_no_word
        verified_piece("commit")
        allowed
        ok("allow", BETA, "--used", "commit", "--pieces", "P1", "--refs",
           "abc1234")
        snap = snapshot

        refute Ledger::CommitWord.given?(snap, snap.pieces.first)
        assert_includes markdown, "by me (standing grant)"
    end
end
