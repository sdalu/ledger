# frozen_string_literal: true

require_relative "helper"

# session-start: the line that has the session ask the user to type
# /orchestration, present whenever a live ledger is in the place, first
# in the context.
class SessionStartSkillTest < HookTest
    LINE = "Ask the user to type /orchestration before anything " \
           "else, unless they already did in this session: ledger " \
           "writes are refused until they do."

    def context(source, **)
        answer = hook("session-start", source:, **)
        answer.out &&
            json(answer).dig("hookSpecificOutput", "additionalContext")
    end

    def test_the_view_opens_with_the_skill_line_when_a_ledger_is_live
        %w[startup resume compact].each do |source|
            assert context(source).start_with?("#{LINE}\n\nLedger "), source
        end
    end

    def test_no_live_ledger_no_skill_line
        assert_nil context("startup", cwd: "/elsewhere")
    end

    def test_clear_shows_the_skill_line_alone
        assert_equal LINE, context("clear")
    end
end
