# frozen_string_literal: true

require_relative "attachments_fixture"
require_relative "builds_fixture"
require_relative "choices_fixture"
require_relative "closed_fixture"
require_relative "diff_fixture"
require_relative "gates_fixture"
require_relative "groups_fixture"
require_relative "head_fixture"
require_relative "index_world"
require_relative "layout_fixture"
require_relative "lead_fixture"
require_relative "live_fixture"
require_relative "long_fixture"
require_relative "loop_fixture"
require_relative "meters_fixture"
require_relative "page_fixture"
require_relative "pairs_fixture"
require_relative "pane_pictures_fixture"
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
        # [tag, fixture, script in test/browser, where] of the checks that each
        # run on a ledger of their own, once per browser, after the shared
        # checks, which read the index's first queue entry and must not meet
        # them; the risk and builds checks send words, which the next must
        # not meet, so they are last, builds reading only its own ledger,
        # and live, which reads only its own ledgers' pages and the
        # index's rows, and layout, whose fixture numbers noticed lines in
        # the journal the others share, last of all. Each script is also
        # given its ledger's address, for the checks that change it with
        # bin/ledger. `where` is what follows the ledger's address in the
        # page's URL: "/cards" for the checks of the cards page, nothing
        # for the ledger's own page.
        OWN = [["long", LongFixture, "long.cjs", "/cards"],
               ["groups", GroupsFixture, "groups.cjs", "/cards"],
               ["choices", ChoicesFixture, "choices.cjs", "/cards"],
               ["loop", LoopFixture, "loop.cjs", "/cards"],
               ["comment", ChoicesFixture, "comment_only.cjs", "/cards"],
               ["options", ChoicesFixture, "option_comments.cjs", "/cards"],
               ["sent", ChoicesFixture, "sent_echo.cjs", "/cards"],
               ["shown", GroupsFixture, "groups_shown.cjs", "/cards"],
               ["sendall", GroupsFixture, "send_all.cjs", "/cards"],
               ["narrow", GroupsFixture, "send_all_narrow.cjs", "/cards"],
               ["plain", GroupsFixture, "send_all_plain.cjs", "/cards"],
               ["ties", TiesFixture, "ties.cjs", "/cards"],
               ["lead", LeadFixture, "lead.cjs", "/cards"],
               ["head", HeadFixture, "head.cjs", "/cards"],
               ["meters", MetersFixture, "meters.cjs", "/cards"],
               ["gates", GatesFixture, "gates.cjs", "/cards"],
               ["closed", ClosedFixture, "closed.cjs"],
               ["diff", DiffFixture, "commit_diff.cjs", "/cards"],
               ["risk", RiskFixture, "risk.cjs", "/cards"],
               ["pairs", PairsFixture, "pairs.cjs", "/cards"],
               ["recommend", RecommendFixture, "recommend.cjs", "/cards"],
               ["builds", BuildsFixture, "builds.cjs", "/cards"],
               ["threads", ThreadsFixture, "threads.cjs"],
               ["requests", ThreadsAnswersFixture, "threads_requests.cjs"],
               ["vocabulary", ThreadsAnswersFixture, "threads_vocabulary.cjs"],
               ["answers", ThreadsAnswersFixture, "threads_answers.cjs"],
               ["kinds", ThreadsAnswersFixture, "threads_kinds.cjs"],
               ["panepics", PanePicturesFixture,
                "threads_pane_pictures.cjs"],
               ["parents", ThreadsParentsFixture, "threads_parents.cjs"],
               ["triggers", ThreadsTriggersFixture, "threads_triggers.cjs"],
               ["flags", ThreadsFlagsFixture, "threads_flags.cjs"],
               ["live", LiveFixture, "live.cjs", "/cards"],
               ["index", IndexWorld, "index.cjs"],
               ["page", PageFixture, "page.cjs"],
               ["actions", PageFixture, "page_actions.cjs"],
               ["layout", LayoutFixture, "layout.cjs"],
               ["attachments", AttachmentsFixture, "attachments.cjs"]].freeze
    end
end
