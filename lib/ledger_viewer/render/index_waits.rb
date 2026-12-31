# frozen_string_literal: true

require "time"

require_relative "helpers"
require_relative "reading"
require_relative "thread_state"
require_relative "threads_band"

module LedgerViewer
    module Render
        # What waits in one ledger, as the index lists it, in three
        # lists that are never mixed: `owed`, what the user owes (a
        # question to answer, a word to give, an answer to read, a fired
        # trigger to pick up), `held`, the questions held until a commit,
        # which are not the user's yet, and `sent`, what the user sent
        # and no session has taken. Each entry is a Wait, the newest
        # movement first.
        class IndexWaits
            # id, title, tag (the words saying why it is listed), view (the
            # page's view its link opens), since (when the wait began, a
            # Time, or nil when it is undated) and moved (when the item
            # last moved, a Time) and attach (what the item carries, by kind:
            # its node's).
            Wait = Data.define(:id, :title, :tag, :view, :since, :moved,
                               :attach)

            # `reading` the ledger's Reading, `tree` its ThreadsTree.
            def initialize(reading, tree)
                @reading = reading
                @tree = tree
            end

            def owed
                @owed ||= newest([*asked, *answers, *fired])
            end

            # The three lists by name, for the index's model.
            def to_h = { owed:, held:, sent: }

            def held
                @held ||= newest(@reading.questions.select { it["preparing"] }
                                         .map { held_wait(it) })
            end

            def sent
                @sent ||= newest(sent_entries.map { sent_wait(*it) })
            end

            private

            def newest(list) = list.sort_by { -it.moved.to_f }

            # The questions to answer and the words to give.
            def asked
                @reading.waiting_on_you.map do |item|
                    id = item["id"]
                    if WaitingOrder.question?(item)
                        wait(id, item["title"], "question", @reading.asked[id])
                    else
                        words = ThreadState.asked(Reading.words(item))
                        wait(id, item["title"], "waits for #{words}",
                             @reading.word_since(item))
                    end
                end
            end

            # The answers filed and not read.
            def answers
                @reading.asks.select { it["state"] == "answered" }.map do |ask|
                    wait(ask["id"], ask["title"], "answer to read",
                         ask["answered_at"], view: "answers")
                end
            end

            # The triggers fired that no note has picked up.
            def fired
                picked = ThreadsBand.pickups(@reading)
                @tree.nodes.filter_map do |node|
                    fired_wait(node) unless picked.include?(node.id)
                end
            end

            def fired_wait(node)
                trigger = @tree.trigger_of(node.id)
                return unless trigger&.fetch(:state) == "fired"

                at = Time.at(trigger[:at] / 1000.0).iso8601 if trigger[:at]
                wait(node.id, node.title, "trigger fired: #{trigger[:spec]}",
                     at)
            end

            def held_wait(question)
                tag = "being prepared by #{question["preparing"]}"
                status = question["preparing_status"].to_s
                tag += " (#{status})" unless status.empty?
                wait(question["id"], question["title"], tag, nil,
                     moved_by: question["preparing"])
            end

            # [the entry, its kind letter] of what was sent, not filed.
            def sent_entries
                questions = @reading.sent_answers.values
                words = @reading.sent_words.values
                [*questions, *words].map { [it, it["ref"]] }
            end

            def sent_wait(entry, id)
                title = (@reading.questions + @reading.pieces)
                        .find { it["id"] == id }&.fetch("title") || id
                tag = "#{Helpers.answer_summary(entry)} · not read yet"
                wait(id, title, tag, entry["at"])
            end

            # SINCE is an ISO time or nil; `moved_by` an item whose last
            # write is when the entry moved, when it is not its own.
            def wait(id, title, tag, since, **more)
                began = Ledger::Text.local_time(since) || parse(since)
                touched = @tree[more.fetch(:moved_by, id)]&.touched
                moved = [began, touched].compact.max || @reading.updated
                Wait.new(id:, title:, tag:, view: more.fetch(:view, "outline"),
                         since: began, moved:,
                         attach: @reading.attachments_of(id))
            end

            def parse(text)
                Time.iso8601(text.to_s) unless text.to_s.empty?
            rescue ArgumentError
                nil
            end
        end
    end
end
