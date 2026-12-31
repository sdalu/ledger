# frozen_string_literal: true

module LedgerViewer
    module Render
        # What a ledger's page is drawn with around its tree: the `stamp`
        # of the page, the form `token`, the `rail`, the index's model
        # (IndexModel) that public/rail.js draws the rail from, and the
        # `model`, the JSON the script draws the views from, which
        # GET /l/ID/model answers too (ThreadsPage.model). STYLES and
        # SCRIPTS are the files of public/ the page carries after the
        # viewer's own, in this order.
        class ThreadsShell < Data.define(:stamp, :token, :rail, :model)
            STYLES = %w[threads.css threads_pane.css threads_moved.css
                        shell.css].freeze
            SCRIPTS = %w[item_code.js attachments.js rail.js threads_layout.js
                         threads.js threads_band.js threads_pane.js
                         threads_staged.js threads_waits.js threads_groups.js
                         shell.js].freeze
        end
    end
end
