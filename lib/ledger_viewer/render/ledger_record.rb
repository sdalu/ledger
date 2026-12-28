# frozen_string_literal: true

require_relative "order"
require_relative "record"

module LedgerViewer
    module Render
        # What a live ledger's page keeps of the old ledger page beside its
        # tree: the Record tab (the ledger's own controls, then the
        # record) and where the pictures are fetched from. Included in
        # LedgerPage, whose kit, waker and note it uses.
        module LedgerRecord
            # Where the page's pictures are fetched from: under a key good
            # for this ledger and an hour, which a frame without a session
            # needs. A page swapped in later carries a fresh one.
            def files_path(lid)
                "/m/k/#{MockupToken.issue(@config.session_secret, lid)}/#{lid}"
            end

            # What the live page's Record tab holds of the old page: the
            # ledger's own controls (the waker's switch, a note to the
            # session, close and abandon, the proposed order of the planned
            # pieces), then the record, the decisions, facts, constraints,
            # criteria and closed questions. `noticed` is [[Z<n>, line]],
            # the codes of the noticed lines the record lists.
            # `states` is {id => state} of the tree's items, for the codes.
            def record(entry, data, token, noticed = [], states = {})
                kit = kit(entry, Reading.new(data), token, states)
                controls(kit, entry, token) + Record.new(kit, noticed).html
            end

            private

            def controls(kit, entry, token)
                reading = kit.reading
                kit.scope.partial(
                    "ledger/record_controls",
                    switch: waker(kit, entry, token).first,
                    note: note(kit), close: kit.word.close(reading),
                    abandon: kit.word.abandon(reading),
                    order: Order.new(kit).html
                )
            end
        end
    end
end
