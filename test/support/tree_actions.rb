# frozen_string_literal: true

require_relative "asks_fixture"
require_relative "threads_page"
require_relative "threads_parents_fixture"

# What the tests of the tree actions sent to /say share: the parents
# fixture's ledger (P13 > P14 > P15 under G2, Z3 under P13, P9 moved under
# P13) with the threads fixture's asks, a signed-in session, and a send of
# one action.
module TreeActions
    include ThreadsPageSupport

    def threads_fixture = ThreadsParentsFixture

    def setup
        super
        AsksFixture.build(@journal, @ledger)
        sign_in
        @filed = entries.length
    end

    # What the viewer sent in these tests, oldest first.
    def sent = entries.drop(@filed)

    # Every table an action must leave alone.
    def items
        %i[pieces questions asks goals noticed tree links].to_h do |table|
            [table, @journal.db[table].order(:id).all]
        end
    end

    # The action ACTION on ITEM with its FIELDS, posted to /say.
    def act(action, item, **fields)
        say([["action", action], ["item", item],
             *fields.map { |name, value| [name.to_s, value] }])
    end

    # What a send changed: the entries and the events.
    def counts = [entries.length, @journal.db[:events].count]
end
