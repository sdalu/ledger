# frozen_string_literal: true

require "ledger/inbox_action"
require "ledger/inbox_action_show"

require_relative "text"

module LedgerViewer
    module Render
        # The entries the user sent about one item, as the pane lists
        # them: each with what it asked in words, its fields, and where it
        # stands: sent (no session has taken it) or filed (taken, and by
        # whom). The ledger's inbox is the only record of them: a reload
        # finds each as it was.
        module PaneEntries
            # One entry: `what` in words, `fields` [[name, value]] and
            # `text`, `taken` the session that filed it (nil while it is
            # only sent).
            Entry = Data.define(:id, :at, :what, :fields, :text, :taken,
                                :kind)
            SKIPPED = %w[id at ref text taken taken_at taken_by malformed
                         action item].freeze

            module_function

            # The Entry list of the inbox rows that name `id`, oldest
            # first.
            def of(inbox, id)
                inbox.select { about?(it, id) }.map { entry(it) }
            end

            def about?(row, id) = row["ref"] == id || row["item"] == id

            def entry(row)
                Entry.new(id: row["id"], at: row["at"], what: what(row),
                          fields: fields(row), text: row["text"].to_s,
                          taken: row["taken"] ? row["taken_by"].to_s : nil,
                          kind: kind(row))
            end

            def kind(row)
                return "tree:#{row["action"]}" if row["action"]
                return "word" unless row["word"].to_s.empty?

                said_kind(row)
            end

            # The kind of an entry that is no action and no word.
            def said_kind(row)
                return "read" if row["read"]
                return "picture" if row["picture"]
                return "answer" if row["choice"] || row["picks"]

                row["ref"] ? "comment" : "note"
            end

            # What the entry asked, in words.
            def what(row)
                return "unreadable entry" if row["malformed"]
                return Ledger::InboxActionShow.about(row) if row["action"]

                what_said(row)
            end

            def what_said(row)
                return "word #{row["word"]}" unless row["word"].to_s.empty?
                return "mark read" if row["read"]
                return "answer" if row["choice"] || row["picks"]
                return "picture request" if row["picture"]
                return "comment" if row["ref"]

                "note to the session"
            end

            def fields(row)
                row.except(*SKIPPED).filter_map do |name, value|
                    next if value.nil? || value == "" || value == false

                    [name, value.is_a?(String) ? value : value.to_s]
                end
            end
        end
    end
end
