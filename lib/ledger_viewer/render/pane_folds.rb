# frozen_string_literal: true

require_relative "pane_withdraw"
require_relative "text"

module LedgerViewer
    module Render
        # The folds under an item's pane (ThreadsPane): the asks under it,
        # what you also asked, its criteria, the decisions about it, its
        # pictures and the inbox entries sent about it.
        module PaneFolds
            Section = Data.define(:key, :title, :html)
            Fold = Data.define(:key, :title, :count, :html, :open)
            MET = { "x" => "met" }.freeze

            private

            def folds
                [asks_fold, also_fold, criteria_fold, decisions_fold,
                 pictures_fold, entries_fold].compact
            end

            def fold(key, title, rows, open: false)
                return if rows.empty?

                Fold.new(key, title, rows.length, rows.join, open)
            end

            def asks_fold
                asks = @tree.children(@node).select { it.kind == :ask }
                fold("asks", "Asks under it", asks.map do |ask|
                    ask_row(ask.id, ask.title, ask.state)
                end)
            end

            def also_fold
                return unless @node.kind == :ask

                rows = @reading.asks.reject { it["id"] == @node.id }
                fold("also", "You also asked", rows.map do |ask|
                    ask_row(ask["id"], ask["title"], ask["state"])
                end, open: true)
            end

            def ask_row(id, title, state)
                "<p>#{@text.link(id)} #{Text.escape(title)} " \
                    "<span class=\"thr-mtag\">#{state}</span></p>"
            end

            # Every criterion is under the first goal today (the ledger
            # names none a goal), and a piece lists the ones it serves.
            def criteria_fold
                ids = served
                rows = @reading.criteria.select do |row|
                    ids.nil? || ids.include?(row["id"])
                end
                title = ids ? "Criteria it serves" : "Criteria"
                fold("crit", title, rows.map { criterion(it) })
            end

            def served
                case @node.kind
                when :goal then @tree.roots.first&.id == @node.id ? nil : []
                when :piece then Array(@row["criteria"]).map { id_of(it) }
                else []
                end
            end

            def id_of(row) = row.is_a?(Hash) ? row["id"] : row

            def criterion(row)
                met = MET.fetch(row["mark"], "open")
                text = @text.html(Text.shorten(row["text"].to_s, 240))
                %(<p id="crit-#{row["id"]}"><b>#{row["id"]}</b> #{met}: ) +
                    "#{text}</p>"
            end

            def decisions_fold
                rows = @reading.decision_rows.select do |row|
                    row["subject"] == @node.id
                end
                fold("dec", "Decisions about it", rows.map { decision(it) })
            end

            def decision(row)
                head = Text.shorten(row["body"].to_s, 70)
                %(<details class="thr-fi"><summary><b>#{row["id"]}</b> ) +
                    "#{Text.escape(row["date"])} #{Text.escape(head)}" \
                    "</summary><p>#{@text.html(row["body"])}</p></details>"
            end

            # The pictures as the cards drew them (Mockups): thumbnails
            # that open in the lightbox, a before/after as one tile,
            # short text figures inline, a flag for a pruned or unpicked
            # one. Open, for what the user came to look at; the request for
            # a picture of an item that has none is in it, closed.
            def pictures_fold
                pictures = Array(@row["pictures"])
                html = pictures_html(pictures) + @forms.picture_ask(pictures)
                return if html.empty?

                Fold.new("pics", "Pictures", pictures.length, html,
                         !pictures.empty?)
            end

            def pictures_html(pictures)
                case @node.kind
                when :piece
                    pictures.empty? ? "" : @mockups.sides(@row)
                when :question then @mockups.layout(pictures).first
                else ""
                end
            end

            def entries_fold
                fold("inbox", "Inbox entries", @entries.map { entry(it) })
            end

            def withdraw(entry)
                PaneWithdraw.new(@views, @scope, lid: @lid, token: @token,
                                                 item: @node.id).html(entry)
            end

            def entry(entry)
                @views.render("ledger/pane_entry", @scope,
                              { entry:, what: @text.html(entry.what),
                                text: @text.html(entry.text),
                                withdraw: (withdraw(entry) unless entry.taken),
                                fields: entry.fields.map do |name, value|
                                    @text.html("#{name} #{value}")
                                end }, verbatim: true)
            end
        end
    end
end
