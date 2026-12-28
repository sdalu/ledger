# frozen_string_literal: true

require_relative "clock"
require_relative "helpers"
require_relative "reading"
require_relative "text"
require_relative "written"

module LedgerViewer
    module Render
        # The head of a ledger page: its name and its goal's short line,
        # what to do first, when it changed, the four tiles; and folded
        # under its details, the settings that are not the work: the
        # waker's switch and wakes (WAKER, drawn by Render::Waker, on
        # when ON), the batch switch the script adds, and the Abandon.
        # Between the details and the tiles, the order and the risk
        # filter of Waiting on you, which the script shows.
        class Head
            # The status line's `Status (TITLE) — `, cut where the counts
            # begin: the page already names its ledger.
            TITLE_HEAD = /\AStatus \(.*?\) — (?=criteria \d)/

            # on: whether the waker is on, nil on a closed ledger, whose
            # head offers nothing to do.
            def initialize(kit, entry, waker, on:, unread: "")
                @scope = kit.scope
                @reading = kit.reading
                @lid = kit.lid
                @word = kit.word
                @entry = entry
                @waker = waker
                @on = on
                @unread = unread
                @live = !on.nil?
            end

            def html
                @scope.partial("ledger/head", locals)
            end

            private

            def locals
                data = @reading
                path = @entry.path
                { lid: @lid, nxt: next_step, tiles:, note: @live,
                  close: @word.close(data), abandon: @word.abandon(data),
                  short:, view:, waker: @waker, unread: @unread, waking:,
                  path: Clock.short(path), status: untitled,
                  name: Helpers.project_name(@entry.project, path),
                  written:,
                  changed: Helpers.when_text(data.updated) }
            end

            # The ledger's last write, and its stale mark.
            def written = Written.html(@reading.updated, @reading.stale_since)

            # What the Details fold's summary says: the waker's state, or
            # that the ledger is closed, which no waker serves.
            def waking
                return "closed" unless @live

                "waker #{@on ? "on" : "off"}"
            end

            # The order and filter of Waiting on you, when something
            # waits to be ordered or filtered; "" otherwise.
            def view
                return "" if @reading.waiting_on_you.empty? || !@live

                @scope.partial("ledger/waiting_view")
            end

            # The newest goal not done, in its one line, or "".
            def short
                goal = @reading.goals.reverse.find { !it["done"] }
                text = goal ? goal["short"].to_s : ""
                text.empty? ? "" : @scope.inline(text)
            end

            # The status line without its title.
            def untitled = @reading.status_text.sub(TITLE_HEAD, "Status — ")

            # What to do first: what has waited longest, a question or a
            # word, or that nothing waits.
            def next_step
                figures = @reading.figures
                first = @reading.waiting_on_you.first
                return answer(first) if first && WaitingOrder.question?(first)
                return word(first) if first
                return fixed("a", "#waiting", "Review what waits on you") if
                    figures.asks.positive?
                return fixed("span", nil, "Ready to close.") if
                    @reading.ready_to_close?

                fixed("span", nil, rest(figures))
            end

            def rest(figures)
                said = figures.sent_text
                return "Nothing waits on you." unless said

                "What you sent (#{said}) is not read yet; " \
                    "nothing else waits on you."
            end

            def fixed(tag, href, text)
                link = href ? %( href="#{href}") : ""
                %(<#{tag} class="next-step"#{link}>#{text}</#{tag}>)
            end

            def answer(question)
                title = long(question["title"])
                id = question["id"]
                fixed("a", "#q-#{id}", "Answer #{id}: #{title}")
            end

            def word(piece)
                words = @scope.words_span(piece, visible: true)
                text = "Your word: #{long(piece["title"])}"
                inner = "#{@scope.code(piece["id"], inert: true)}" \
                        "<span class=\"next-text\">#{text}</span>#{words}"
                fixed("a", "#p-#{piece["id"]}", inner)
            end

            # A title, cut when long, escaped.
            def long(title) = Text.escape(Text.shorten(title, 90))

            def tiles
                figures = @reading.figures
                @scope.partial("ledger/tiles", lid: @lid, c: figures,
                                               asked: asked(figures),
                                               waiting: @live)
            end

            # The Waiting-on-you tile's line: how long, and what is not
            # ready.
            def asked(figures)
                sent = figures.sent_text&.then { "#{it} sent" }
                parts = [longest(figures), sent,
                         preparing(figures.preparing)].compact
                return parts.join(" · ") unless parts.empty?

                figures.asks.positive? ? "" : "nothing asked"
            end

            def longest(figures)
                return unless figures.asks.positive? && !figures.waits.empty?

                first = figures.waits.min_by { Ledger::Text.local_time(it) }
                "longest #{Age.of(Ledger::Text.waited(first))}"
            end

            def preparing(count)
                "#{count} being prepared" if count.positive?
            end
        end
    end
end
