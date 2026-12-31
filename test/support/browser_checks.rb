# frozen_string_literal: true

require_relative "attachments_fixture"
require_relative "closed_fixture"
require_relative "grant_fixture"
require_relative "index_world"
require_relative "item_codes_fixture"
require_relative "layout_fixture"
require_relative "moved_fixture"
require_relative "page_fixture"
require_relative "pane_pictures_fixture"
require_relative "ported_fixture"
require_relative "threads_answers_fixture"
require_relative "threads_deep_fixture"
require_relative "threads_fixture"
require_relative "threads_flags_fixture"
require_relative "threads_parents_fixture"
require_relative "threads_triggers_fixture"

module BrowserRun
    # The browser checks that run on a ledger of their own, read by
    # test/browser_run.rb: one row per check.
    module BrowserChecks
        # [tag, fixture, script in test/browser] of the checks that each
        # run on a ledger of their own, once per browser, after the shared
        # checks, which read the index's first queue entry and must not meet
        # them; the moved and ported checks send words to their own ledgers,
        # and layout, whose fixture numbers noticed lines in the journal the
        # others share, is last of all. Each script is also given its
        # ledger's address, for the checks that change it with bin/ledger,
        # and opens the ledger's own page.
        OWN = [["closed", ClosedFixture, "closed.cjs"],
               ["threads", ThreadsFixture, "threads.cjs"],
               ["requests", ThreadsAnswersFixture, "threads_requests.cjs"],
               ["vocabulary", ThreadsAnswersFixture, "threads_vocabulary.cjs"],
               ["answers", ThreadsAnswersFixture, "threads_answers.cjs"],
               ["kinds", ThreadsAnswersFixture, "threads_kinds.cjs"],
               ["panepics", PanePicturesFixture,
                "threads_pane_pictures.cjs"],
               ["parents", ThreadsParentsFixture, "threads_parents.cjs"],
               ["maproot", ThreadsDeepFixture, "threads_map_root.cjs"],
               ["triggers", ThreadsTriggersFixture, "threads_triggers.cjs"],
               ["flags", ThreadsFlagsFixture, "threads_flags.cjs"],
               ["grant", GrantFixture, "grant.cjs"],
               ["index", IndexWorld, "index.cjs"],
               ["page", PageFixture, "page.cjs"],
               ["actions", PageFixture, "page_actions.cjs"],
               ["codes", ItemCodesFixture, "item_codes.cjs"],
               ["layout", LayoutFixture, "layout.cjs"],
               ["attachments", AttachmentsFixture, "attachments.cjs"],
               ["moved", MovedFixture, "moved.cjs"],
               ["ported", PortedFixture, "ported.cjs"],
               ["rail", PortedFixture, "rail.cjs"],
               ["live_pages", PortedFixture, "live_pages.cjs"]].freeze
    end
end
