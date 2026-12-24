# frozen_string_literal: true

require "time"

module LedgerViewer
    module Render
        # The rows of the Answers view (docs: the threads design, U4):
        # every ask with its full answer, the settled ones first (those
        # whose thread is done, and those another ask replaced), then the
        # others, oldest first within each. Each row ends with the asks
        # you also have to read, the unread ones other than itself, by
        # title. Derived from the reading and the tree, never stored; the
        # script only draws them.
        class ThreadsAsks
            # One ask of the view: `thread` the id it sits under and
            # `thread_title` its title, `asked` ms, `unread` the answer is
            # filed and not read, `sent` a mark read waits for the session
            # to file it, `settled` its thread is done or it is replaced,
            # `also` [[id, title]] of the other unread asks.
            Row = Data.define(:id, :title, :quote, :state, :answer, :asked,
                              :thread, :thread_title, :superseded_by,
                              :unread, :sent, :settled, :also)

            SETTLED_THREAD = %i[done].freeze

            def initialize(reading, tree)
                @reading = reading
                @tree = tree
            end

            def rows
                asks = @reading.asks
                unread = asks.select { it["state"] == "answered" }
                ordered(asks.map { row(it, unread) })
            end

            private

            def ordered(rows)
                rows.sort_by.with_index do |row, at|
                    [row.settled ? 0 : 1, row.asked, at]
                end
            end

            def row(ask, unread)
                node = @tree[ask["id"]]
                thread = @tree[node.parent]
                Row.new(**own(ask), thread: thread&.id,
                                    thread_title: thread&.title,
                                    unread: node.unread, sent: sent?(ask),
                                    settled: settled?(ask, thread),
                                    also: also(ask, unread))
            end

            # What the ask says of itself, `asked` in ms.
            def own(ask)
                columns = ask.slice(*%w[id title quote state answer
                                        superseded_by])
                columns.transform_keys(&:to_sym)
                       .merge(asked: (Time.iso8601(ask["asked_at"]).to_f *
                                      1000).round)
            end

            def settled?(ask, thread)
                ask["state"] == "superseded" ||
                    SETTLED_THREAD.include?(thread&.state)
            end

            def also(ask, unread)
                unread.reject { it["id"] == ask["id"] }
                      .map { it.values_at("id", "title") }
            end

            # A mark read the viewer sent that no session filed.
            def sent?(ask)
                ask["state"] == "answered" &&
                    !@reading.unfiled_on(ask["id"]).empty?
            end
        end
    end
end
