# frozen_string_literal: true

require "json"

module LedgerViewer
    module Render
        # The Withdraw control of an entry sent and not filed, in the pane
        # of the item it is about: a form posting to /l/ID/withdraw, whose
        # `data-restore` says which form of the pane takes what the entry
        # said back (the page's script puts it there once the entry is
        # gone, so nothing typed is lost).
        class PaneWithdraw
            # What a pick-up note opens with.
            PICKUP = "Pick up"

            # `item`: the code of the item whose pane it is.
            def initialize(views, scope, lid:, token:, item:)
                @views = views
                @scope = scope
                @lid = lid
                @token = token
                @item = item
            end

            def html(entry)
                @views.render("ledger/pane_withdraw", @scope,
                              { lid: @lid, token: @token, entry:,
                                restore: JSON.generate(restore(entry)) },
                              verbatim: true)
            end

            private

            # {form, action, fields}: the form of the pane that sent the
            # entry, and the fields it held, the text first.
            def restore(entry)
                form, action = target(entry)
                fields = { "text" => text(entry, form) }
                entry.fields.each { |name, value| fields[name] = value }
                { form:, action:, fields: }
            end

            def target(entry)
                kind = entry.kind
                return ["tree", kind.delete_prefix("tree:")] if
                    kind.start_with?("tree:")
                return [kind, nil] unless kind == "note"

                [entry.text.start_with?(PICKUP) ? "pickup" : "comment", nil]
            end

            # The text as the form held it: a note about the item carries
            # the form's prefix.
            def text(entry, form)
                return entry.text unless form == "comment"

                entry.text.delete_prefix("On #{@item}: ")
            end
        end
    end
end
