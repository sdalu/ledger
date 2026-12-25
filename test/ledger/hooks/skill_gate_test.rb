# frozen_string_literal: true

require_relative "helper"
require_relative "skill_gate_case"

# skill-gate: in the main session, a bin/ledger writer waits for the
# orchestration skill's invocation, found in the session's transcript.
class SkillGateTest < HookTest
    include SkillGateCase

    def test_a_writer_without_the_skill_call_is_refused
        out = gate("bin/ledger piece #{ADDRESS} P1 --status out",
                   lines: ['{"type":"user"}'])

        assert_equal "deny", out["permissionDecision"]
        assert_match(/orchestration or threads skill must be invoked with/,
                     out["permissionDecisionReason"])
        assert_match(/retry the command/, out["permissionDecisionReason"])
        refute_path_exists kept
    end

    def test_a_writer_after_the_skill_call_passes_and_is_remembered
        assert_nil gate("bin/ledger piece x", lines: [SKILL_CALL])
        assert_path_exists kept
        assert_nil gate("bin/ledger piece x", lines: [])
    end

    def test_a_plugin_qualified_name_and_a_slash_command_count
        qualified = SKILL_CALL.sub('"orchestration"', '"ledger:orchestration"')
        assert_nil gate("bin/ledger piece x", lines: [qualified])
        File.delete(kept)
        slash = '{"content":"<command-name>/orchestration</command-name>"}'
        assert_nil gate("bin/ledger piece x", lines: [slash])
    end

    def test_a_typed_slash_command_record_passes
        record = '{"type":"user","message":{"content":' \
                 '"<command-name>/orchestration</command-name>"}}'

        assert_nil gate("bin/ledger piece x", lines: [record])
    end

    def test_a_resumed_session_without_the_call_is_refused
        resumed = '{"type":"user","message":{"content":"continue"}}'

        assert gate("bin/ledger piece x", lines: [resumed])
        refute_path_exists kept
    end

    def test_another_skill_does_not_count
        other = SKILL_CALL.sub("orchestration", "ruby")
        talk = '{"text":"the orchestration skill"}'

        assert gate("bin/ledger piece x", lines: [other, talk])
    end

    def test_read_only_words_pass
        ["bin/ledger show A", "bin/ledger check --peek A",
         "bin/ledger status", "bin/ledger stats", "bin/ledger survey",
         "bin/ledger match A some words",
         "bin/ledger brief A P1", "bin/ledger help", "bin/ledger inbox",
         "bin/ledger --help"].each do |command|
            assert_nil gate(command, lines: []), command
        end
    end

    def test_check_without_peek_is_a_writer
        assert gate("bin/ledger check A", lines: [])
        assert gate("bin/ledger check --final A", lines: [])
    end

    def test_launchers_and_shells_are_read_through
        ["nice -n 5 bin/ledger word A", "env A=1 ledger fact",
         "/opt/bin/low-priority bin/ledger decide",
         "sh -c 'echo hi && bin/ledger piece A'", "sh bin/ledger piece A",
         "echo hi; bin/ledger undo"].each do |command|
            assert gate(command, lines: []), command
        end
    end

    def test_other_commands_pass
        assert_nil gate("git status", lines: [])
        assert_nil gate("echo bin/ledger piece", lines: [])
        assert_nil gate("grep ledger README.md", lines: [])
    end

    def test_a_delegate_passes
        assert_nil gate("bin/ledger piece x", lines: [], agent_id: "a1")
    end

    def test_no_live_ledger_passes
        assert_nil gate("bin/ledger piece x", lines: [], cwd: "/elsewhere")
    end

    def test_a_missing_transcript_passes
        assert_nil gate("bin/ledger piece x", lines: nil)
    end

    def test_a_remembered_call_skips_the_scan
        gate("bin/ledger piece x", lines: [SKILL_CALL])

        assert_nil gate("bin/ledger piece x", lines: nil)
    end
end
