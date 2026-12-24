# frozen_string_literal: true

require "time"

require_relative "thread_state"
require_relative "threads_asks"

module LedgerViewer
    module Render
        # The asks as nodes of the threads tree: each under the item it
        # sits under when the document holds that item, else under the
        # first goal; its state a thread's (ThreadState.of_ask), `unread`
        # while its answer is filed and not read, its times its own (an ask
        # has no event rows in the tree's facts). Mixed into ThreadsTree,
        # whose `node` and first goal it uses.
        module ThreadsAskNodes
            ASK_TIMES = %w[asked_at answered_at read_at acted_at].freeze

            # The rows of the Answers view (ThreadsAsks), in its order.
            def answers = @answers ||= ThreadsAsks.new(@reading, self).rows

            private

            def asks
                held = sat_under.to_set { it["id"] }
                @reading.asks.map do |ask|
                    state, reason = ThreadState.of_ask(ask)
                    parent = held.include?(ask["under"]) ? ask["under"] : @first
                    opened, touched = ask_times(ask)
                    node(:ask, ask["id"], title: ask["title"], state:, reason:,
                                          parent:)
                        .with(opened:, touched:,
                              unread: ask["state"] == "answered")
                end
            end

            # The goals, pieces and questions of the document: what an ask
            # can sit under.
            def sat_under
                [*@reading.goals, *@reading.pieces, *@reading.questions,
                 *@reading.closed_questions]
            end

            # [asked, last moved] as Time.
            def ask_times(ask)
                times = ask.values_at(*ASK_TIMES).compact
                           .map { Time.iso8601(it) }
                [times.first, times.max]
            end
        end
    end
end
