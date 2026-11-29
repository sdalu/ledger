# frozen_string_literal: true

require_relative "collector"
require_relative "waiting_view"

module LedgerViewer
    module Render
        # The index page: the ledgers themselves, from their documents;
        # then one queue of what waits on the user across every ledger,
        # oldest wait first unless the script orders it by risk, each row
        # with its risk meter; then what is the sessions' turn.
        class Index
            def initialize(views, scope, page)
                @views = views
                @scope = scope
                @page = page
            end

            # entries: the Ledgers::Entry list; readings: {id => its JSON
            # v1 document}; stamp: Stamp.of(entries).
            def html(entries, readings, stamp)
                found = Collector.new(@scope)
                entries.each { found.add(it, readings.fetch(it.id)) }
                queue = queue_of(found.queue)
                body = @scope.partial("index/body", **parts(found, queue))
                @page.html(title: title(queue), body:, stamp:, index: true)
            end

            private

            # Stable: ties keep the order the ledgers were found in. Each
            # row carries its rating and its place for the script's order
            # and filter.
            def queue_of(items)
                items.sort_by { it[0..3] }.each_with_index.map do |item, at|
                    WaitingView.stamp(item.last, item[-2], at)
                end
            end

            def title(queue)
                head = "What waits on you"
                queue.empty? ? head : "(#{queue.length}) #{head}"
            end

            def parts(found, queue)
                { summary: summary(found).join(" · "), queue:,
                  theirs: found.theirs,
                  rows: found.rows.sort.map(&:last) }
            end

            # The line under the title: what the page counts, in order.
            def summary(found)
                totals = found.totals
                asks, words, sent, prepared = totals.values_at(
                    :asks, :words, :sent, :prepared
                )
                [phrase(asks, "question"), phrase(words, "word", " to give"),
                 phrase(sent, "answer", " sent, not read by the session yet"),
                 ("#{prepared} being prepared" if prepared.positive?)].compact
            end

            def phrase(count, noun, tail = "")
                return unless count.positive?

                "#{count} #{noun}#{Helpers.plural(count)}#{tail}"
            end
        end
    end
end
