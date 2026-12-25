# frozen_string_literal: true

require_relative "helper"
require_relative "skill_gate_case"

# skill-gate: the threads skill lifts the gate as orchestration does.
class SkillGateThreadsTest < HookTest
    include SkillGateCase

    def test_the_threads_skill_lifts_the_gate_too
        threads = SKILL_CALL.sub(%("orchestration"), %("threads"))
        assert_nil gate("bin/ledger piece x", lines: [threads])
        File.delete(kept)
        slash = %({"content":"<command-name>/threads</command-name>"})
        assert_nil gate("bin/ledger piece x", lines: [slash])
    end
end
