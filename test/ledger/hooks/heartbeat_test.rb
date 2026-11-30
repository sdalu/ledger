# frozen_string_literal: true

require_relative "helper"

# The heartbeat: the last status line a `ledger check|status` printed
# goes to the user; any other command is silent.
class HeartbeatTest < HookTest
    STATUS = "Status (Build it) — criteria 0/1 · pieces 0/0 verified"

    def beat(command, response)
        hook("heartbeat", tool_name: "Bash",
                          tool_input: { command: }, tool_response: response)
    end

    def test_the_last_status_line_of_a_check_is_shown
        answer = beat("bin/ledger check /w/LEDGER.md",
                      { stdout: "Status (Old) — x\nok x\n#{STATUS}\n" })

        assert_equal({ "systemMessage" => STATUS }, json(answer))
    end

    def test_status_and_a_response_as_text_or_list_are_read
        answer = beat("ledger status /w/LEDGER.md", [STATUS])

        assert_equal STATUS, json(answer)["systemMessage"]
    end

    def test_other_commands_and_no_status_line_are_silent
        [["bin/ledger-viewer status", { stdout: STATUS }],
         ["bin/ledger show /w/LEDGER.md", { stdout: STATUS }],
         ["bin/ledger check /w/LEDGER.md", { stdout: "ok x" }]]
            .each do |command, response|
            assert_nil beat(command, response).out, command
        end
    end

    def test_another_tool_is_silent
        assert_nil hook("heartbeat", tool_name: "Read").out
    end

    def labels = db[:outcomes].where(rule: "status-label").order(:id)

    def test_a_status_line_records_its_title_once_while_it_is_unchanged
        ENV["CLAUDE_CODE_SESSION_ID"] = "s5"
        3.times { beat("bin/ledger check /w/LEDGER.md", { stdout: STATUS }) }
        beat("ledger status /w/LEDGER.md", [STATUS.sub("Build it", "Other")])

        assert_equal [["practice", @ledger[:id], "s5", "Build it"],
                      ["practice", @ledger[:id], "s5", "Other"]],
                     labels.select_map(%i[kind ledger_id session detail])
    ensure
        ENV.delete("CLAUDE_CODE_SESSION_ID")
    end

    def test_a_line_with_no_title_or_no_line_records_nothing
        beat("bin/ledger check /w/LEDGER.md", { stdout: "Status — x" })
        beat("bin/ledger check /w/LEDGER.md", { stdout: "ok x" })
        beat("bin/ledger show /w/LEDGER.md", { stdout: STATUS })

        assert_empty labels.all
    end

    def test_a_failing_recorder_leaves_the_message_as_it_was
        db.drop_table(:outcomes)
        answer = beat("bin/ledger check /w/LEDGER.md", { stdout: STATUS })

        assert_equal({ "systemMessage" => STATUS }, json(answer))
    end
end
