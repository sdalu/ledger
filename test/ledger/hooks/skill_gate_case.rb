# frozen_string_literal: true

require "fileutils"

# The skill gate tests share these: a transcript of given lines, the
# hook run on a command, and the file a hit is kept in.
module SkillGateCase
    SESSION = "s-skill-1"
    SKILL_CALL = '{"type":"tool_use","name":"Skill",' \
                 '"input":{"skill":"orchestration"}}'

    def transcript(*lines)
        path = File.join(@dir, "transcript.jsonl")
        File.write(path, lines.map { "#{it}\n" }.join)
        path
    end

    def gate(command, lines: [], cwd: HookTest::PLACE, **extra)
        path = lines.nil? ? File.join(@dir, "none.jsonl") : transcript(*lines)
        answer = hook("skill-gate", cwd:, session_id: SESSION,
                                    transcript_path: path,
                                    tool_name: "Bash",
                                    tool_input: { command: }, **extra)
        answer.out && json(answer)["hookSpecificOutput"]
    end

    def kept
        File.join(File.dirname(ENV.fetch("LEDGER_JOURNAL")), "skill_calls",
                  SESSION)
    end

    def teardown
        FileUtils.rm_f(kept)
        super
    end
end
