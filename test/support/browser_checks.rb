# frozen_string_literal: true

require_relative "builds_fixture"
require_relative "choices_fixture"
require_relative "closed_fixture"
require_relative "diff_fixture"
require_relative "gates_fixture"
require_relative "groups_fixture"
require_relative "head_fixture"
require_relative "lead_fixture"
require_relative "live_fixture"
require_relative "long_fixture"
require_relative "loop_fixture"
require_relative "meters_fixture"
require_relative "pairs_fixture"
require_relative "recommend_fixture"
require_relative "risk_fixture"
require_relative "threads_answers_fixture"
require_relative "threads_fixture"
require_relative "threads_flags_fixture"
require_relative "threads_parents_fixture"
require_relative "threads_triggers_fixture"
require_relative "ties_fixture"

module BrowserRun
    # The browser checks that run on a ledger of their own, read by
    # test/browser_run.rb: one row per check.
    module BrowserChecks
        # [tag, fixture, script in test/browser] of the checks that each
        # run on a ledger of their own, once per browser, after the shared
        # checks, which read the index's first queue entry and must not meet
        # them; the risk and builds checks send words, which the next must
        # not meet, so they are last, builds reading only its own ledger,
        # and live, which reads only its own ledgers' pages and the
        # index's rows. Each script is also given its ledger's address,
        # for the checks that change it with bin/ledger.
        OWN = [["long", LongFixture, "long.cjs"],
               ["groups", GroupsFixture, "groups.cjs"],
               ["choices", ChoicesFixture, "choices.cjs"],
               ["loop", LoopFixture, "loop.cjs"],
               ["comment", ChoicesFixture, "comment_only.cjs"],
               ["options", ChoicesFixture, "option_comments.cjs"],
               ["sent", ChoicesFixture, "sent_echo.cjs"],
               ["shown", GroupsFixture, "groups_shown.cjs"],
               ["sendall", GroupsFixture, "send_all.cjs"],
               ["narrow", GroupsFixture, "send_all_narrow.cjs"],
               ["plain", GroupsFixture, "send_all_plain.cjs"],
               ["ties", TiesFixture, "ties.cjs"],
               ["lead", LeadFixture, "lead.cjs"],
               ["head", HeadFixture, "head.cjs"],
               ["meters", MetersFixture, "meters.cjs"],
               ["gates", GatesFixture, "gates.cjs"],
               ["closed", ClosedFixture, "closed.cjs"],
               ["diff", DiffFixture, "commit_diff.cjs"],
               ["queue", RiskFixture, "index_risk.cjs"],
               ["risk", RiskFixture, "risk.cjs"],
               ["pairs", PairsFixture, "pairs.cjs"],
               ["recommend", RecommendFixture, "recommend.cjs"],
               ["builds", BuildsFixture, "builds.cjs"],
               ["threads", ThreadsFixture, "threads.cjs"],
               ["answers", ThreadsAnswersFixture, "threads_answers.cjs"],
               ["parents", ThreadsParentsFixture, "threads_parents.cjs"],
               ["triggers", ThreadsTriggersFixture, "threads_triggers.cjs"],
               ["flags", ThreadsFlagsFixture, "threads_flags.cjs"],
               ["live", LiveFixture, "live.cjs"]].freeze
    end
end
