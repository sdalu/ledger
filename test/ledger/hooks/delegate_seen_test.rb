# frozen_string_literal: true

require "fileutils"

require_relative "helper"
require_relative "delegate_transcripts"

# delegate-seen: a call carrying agent_id is a delegate's; on its first
# call the head of its own transcript names its piece (Piece: header) and
# its gate commands (Gates: header), and every call is then recorded
# against that piece. Nothing reaches the ledger.
class DelegateSeenTest < HookTest
    include DelegateTranscripts

    def test_a_gate_remark_in_parentheses_is_left_out
        gates = "Gates: /opt/bin/low-priority bundle exec rake " \
                "(suite then rubocop) must be green"
        transcript("a1", "P1", gates:)
        call("a1")
        bound = lines.find { it[0] == "B" }

        assert_equal ["/opt/bin/low-priority bundle exec rake"],
                     JSON.parse(bound.last)
    end

    def test_the_first_call_binds_the_agent_to_the_piece_its_brief_names
        transcript("a1", "P1")
        call("a1")
        bound = lines.first

        assert_equal %W[B a1 #{ADDRESS} P1], bound.values_at(0, 2, 3, 4)
        assert_equal ["bundle exec rake"], JSON.parse(bound.last)
        assert_equal %w[C a1 pre], lines.last.values_at(0, 2, 3)
    end

    def test_two_agents_in_parallel_each_keep_their_own_piece
        transcript("a1", "P1")
        transcript("a2", "P2")
        call("a1", "Grep")
        call("a2", "Write")
        call("a1", "Edit", event: "PostToolUse")

        assert_equal "Edit", seen("P1").last_tool
        assert_equal "Write", seen("P2").last_tool
        assert_equal 2, lines.map(&:first).count("B")
    end

    def test_the_agents_own_transcript_path_is_preferred
        transcript("a1", "P1")
        elsewhere = transcript("a1", "P2", path: File.join(@dir, "x.jsonl"))
        hook("delegate-seen", session_id: SESSION, agent_id: "a1",
                              transcript_path: main, tool_name: "Read",
                              agent_transcript_path: elsewhere,
                              hook_event_name: "PreToolUse")

        assert_equal "P2", lines.first[4]
    end

    def test_a_brief_with_no_piece_header_or_no_transcript_records_nothing
        call("a0")
        transcript("a1", nil)
        call("a1")

        assert_empty lines
    end

    def test_the_sessions_own_calls_are_not_a_delegates
        transcript("a1", "P1")
        hook("delegate-seen", session_id: SESSION, tool_name: "Read",
                              transcript_path: main,
                              hook_event_name: "PreToolUse", tool_input: {})

        assert_empty lines
    end

    def test_an_agent_id_that_is_no_file_name_records_nothing
        call("../a1")

        refute_path_exists File.join(@dir, "state", "delegates")
    end

    def test_a_gate_command_is_running_between_its_pre_and_its_post
        transcript("a1", "P1")
        call("a1", "Bash", command: "/opt/bin/low-priority bundle exec  rake")

        assert_equal "bundle exec rake", seen("P1").gate
        call("a1", "Bash", event: "PostToolUse",
                           command: "/opt/bin/low-priority bundle exec rake")

        assert_nil seen("P1").gate
    end

    def test_a_later_agent_on_a_piece_replaces_the_earlier_ones_sight
        transcript("a1", "P1")
        transcript("a2", "P1")
        call("a1", "Grep")
        call("a2", "Write")

        assert_equal "Write", seen("P1").last_tool
    end

    def test_a_session_file_older_than_a_week_goes_when_another_is_written
        transcript("a1", "P1")
        old, fresh = %w[s-old s-fresh].map { Ledger::Delegates.file(it) }
        FileUtils.mkdir_p(File.dirname(old))
        [old, fresh].each { File.write(it, "") }
        week = Time.now - (8 * 86_400)
        File.utime(week, week, old)
        call("a1")

        kept = [old, fresh, Ledger::Delegates.file(SESSION)]

        there = kept.map { File.exist?(it) }

        assert_equal [false, true, true], there
    end

    def test_the_launcher_runs_it_without_bundler
        transcript("a1", "P1")
        payload = { session_id: SESSION, agent_id: "a1", tool_name: "Read",
                    transcript_path: main, hook_event_name: "PreToolUse" }
        _, _, status = launch("delegate-seen", payload,
                              "BUNDLE_GEMFILE" => "/nonexistent/Gemfile")

        assert_equal 0, status.exitstatus
        assert_equal %w[B C], lines.map(&:first)
    end
end
