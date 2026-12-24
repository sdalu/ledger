# frozen_string_literal: true

require_relative "asks_fixture"
require_relative "threads_fixture"

# The threads fixture's ledger with the user's asks on it (AsksFixture):
# what the Answers view of test/browser/threads_answers.cjs reads, on a
# ledger of its own so that the counts of threads.cjs stay as they are.
module ThreadsAnswersFixture
    def self.build(journal, address)
        ThreadsFixture.build(journal, address)
        AsksFixture.build(journal, address)
    end
end
